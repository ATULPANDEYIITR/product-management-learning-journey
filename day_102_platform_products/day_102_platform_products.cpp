#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

/*
 * Platform Products: Repository-Independent Governance Engine
 *
 * C++17 implementation of a multi-sided platform ecosystem.
 *
 * Focus:
 * - Platform and API product lifecycle
 * - Developer and application registration
 * - Subscription and quota enforcement
 * - API authorization and metering
 * - Provider-consumer network effects
 * - Platform health and growth analysis
 * - Atomic in-memory usage accounting
 *
 * Compile:
 * g++ -std=c++17 -O2 -Wall -Wextra -pedantic platform.cpp -o platform
 */

namespace platform {

enum class PlatformState {
    Active,
    Maintenance,
    Suspended
};

enum class DeveloperState {
    Pending,
    Verified,
    Suspended
};

enum class ApplicationState {
    Draft,
    Submitted,
    Approved,
    Rejected,
    Suspended
};

enum class ParticipantRole {
    Provider,
    Consumer,
    Both
};

enum class SubscriptionState {
    Active,
    Cancelled,
    Expired
};

enum class ApiStatus {
    Success,
    Unauthorized,
    QuotaExceeded,
    Unavailable,
    InvalidRequest
};

class PlatformException : public std::runtime_error {
public:
    explicit PlatformException(const std::string& message)
        : std::runtime_error(message) {}
};

class ValidationException : public PlatformException {
public:
    using PlatformException::PlatformException;
};

class AuthorizationException : public PlatformException {
public:
    using PlatformException::PlatformException;
};

class QuotaException : public PlatformException {
public:
    using PlatformException::PlatformException;
};

class StateException : public PlatformException {
public:
    using PlatformException::PlatformException;
};

// ============================================================
// DOMAIN STRUCTURES
// ============================================================

struct ApiEndpoint {
    std::string path;
    std::string method;
    std::string scope;
    std::uint64_t quotaCost{1};
};

struct ApiProduct {
    std::string id;
    std::string name;
    std::string version;
    std::vector<ApiEndpoint> endpoints;
    bool active{true};

    const ApiEndpoint* findEndpoint(
        const std::string& method,
        const std::string& path
    ) const {
        const auto it = std::find_if(
            endpoints.begin(),
            endpoints.end(),
            [&](const ApiEndpoint& endpoint) {
                return endpoint.method == method &&
                       endpoint.path == path;
            }
        );

        return it == endpoints.end() ? nullptr : &(*it);
    }
};

struct Developer {
    std::string id;
    std::string organization;
    std::string email;
    DeveloperState state{DeveloperState::Pending};
};

struct Application {
    std::string id;
    std::string developerId;
    std::string productId;
    std::string name;
    std::set<std::string> requestedScopes;
    std::set<std::string> approvedScopes;
    ApplicationState state{ApplicationState::Draft};
    std::uint64_t totalRequests{0};
};

struct Subscription {
    std::string id;
    std::string applicationId;
    std::string tier;
    std::uint64_t quota{0};
    std::uint64_t usage{0};
    double pricePerThousand{0.0};
    SubscriptionState state{SubscriptionState::Active};

    std::uint64_t remaining() const {
        return quota > usage ? quota - usage : 0;
    }

    double estimatedRevenue() const {
        return static_cast<double>(usage) *
               pricePerThousand / 1000.0;
    }
};

struct Participant {
    std::string id;
    ParticipantRole role;
    double quality{1.0};
};

struct UsageResult {
    ApiStatus status;
    std::uint64_t consumed{0};
    double estimatedCharge{0.0};
    std::string message;
};

struct NetworkMetrics {
    std::size_t providers{0};
    std::size_t consumers{0};
    double directValue{0.0};
    double crossSideValue{0.0};
    double qualityAdjustedValue{0.0};
};

// ============================================================
// NETWORK EFFECTS
// ============================================================

class NetworkAnalyzer {
public:
    static double metcalfeValue(std::size_t participants) {
        return static_cast<double>(participants) *
               static_cast<double>(participants - (participants > 0)) /
               2.0;
    }

    static NetworkMetrics evaluate(
        const std::vector<Participant>& participants
    ) {
        NetworkMetrics result;

        double providerQuality = 0.0;
        double consumerQuality = 0.0;

        for (const auto& participant : participants) {
            if (participant.role == ParticipantRole::Provider ||
                participant.role == ParticipantRole::Both) {
                ++result.providers;
                providerQuality += participant.quality;
            }

            if (participant.role == ParticipantRole::Consumer ||
                participant.role == ParticipantRole::Both) {
                ++result.consumers;
                consumerQuality += participant.quality;
            }
        }

        const double providerAverage = result.providers
            ? providerQuality / result.providers
            : 0.0;

        const double consumerAverage = result.consumers
            ? consumerQuality / result.consumers
            : 0.0;

        result.directValue =
            metcalfeValue(result.providers) +
            metcalfeValue(result.consumers);

        result.crossSideValue =
            static_cast<double>(result.providers) *
            static_cast<double>(result.consumers);

        const double quality = (
            result.providers && result.consumers
        ) ? (providerAverage + consumerAverage) / 2.0 : 0.0;

        result.qualityAdjustedValue =
            result.crossSideValue * quality;

        return result;
    }
};

// ============================================================
// PLATFORM GOVERNANCE ENGINE
// ============================================================

class PlatformEngine {
private:
    std::string platformId_;
    std::string name_;

    PlatformState state_{PlatformState::Active};

    std::uint64_t globalQuota_;
    std::uint64_t globalUsage_{0};

    std::unordered_map<std::string, ApiProduct> products_;
    std::unordered_map<std::string, Developer> developers_;
    std::unordered_map<std::string, Application> applications_;
    std::unordered_map<std::string, Subscription> subscriptions_;
    std::unordered_map<std::string, std::string> credentials_;

    std::vector<Participant> participants_;
    std::vector<std::string> audit_;

    static void validateText(
        const std::string& value,
        const std::string& field
    ) {
        if (value.empty() || value.size() > 128) {
            throw ValidationException("Invalid " + field);
        }
    }

    template <typename Map>
    static auto require(
        Map& collection,
        const std::string& id,
        const std::string& entity
    ) -> decltype(collection.begin()->second)& {
        const auto it = collection.find(id);

        if (it == collection.end()) {
            throw ValidationException("Unknown " + entity + ": " + id);
        }

        return it->second;
    }

    void record(const std::string& event) {
        audit_.push_back(event);
    }

public:
    PlatformEngine(
        std::string platformId,
        std::string name,
        std::uint64_t globalQuota
    )
        : platformId_(std::move(platformId)),
          name_(std::move(name)),
          globalQuota_(globalQuota) {

        validateText(platformId_, "platform ID");
        validateText(name_, "platform name");

        if (globalQuota_ == 0) {
            throw ValidationException("Global quota must be positive");
        }
    }

    void registerProduct(ApiProduct product) {
        validateText(product.id, "product ID");

        if (products_.count(product.id)) {
            throw ValidationException("Duplicate API product");
        }

        if (product.endpoints.empty()) {
            throw ValidationException("Product requires endpoints");
        }

        std::set<std::pair<std::string, std::string>> uniqueEndpoints;

        for (const auto& endpoint : product.endpoints) {
            validateText(endpoint.path, "endpoint path");
            validateText(endpoint.scope, "endpoint scope");

            if (endpoint.path.front() != '/') {
                throw ValidationException(
                    "Endpoint path must begin with /"
                );
            }

            if (endpoint.quotaCost == 0) {
                throw ValidationException(
                    "Endpoint quota cost must be positive"
                );
            }

            if (!uniqueEndpoints.emplace(
                    endpoint.method,
                    endpoint.path
                ).second) {
                throw ValidationException("Duplicate endpoint");
            }
        }

        const std::string id = product.id;
        products_.emplace(id, std::move(product));
        record("PRODUCT_REGISTERED:" + id);
    }

    void registerDeveloper(Developer developer) {
        validateText(developer.id, "developer ID");
        validateText(developer.organization, "organization");
        validateText(developer.email, "email");

        if (developers_.count(developer.id)) {
            throw ValidationException("Duplicate developer");
        }

        for (const auto& [id, existing] : developers_) {
            if (existing.email == developer.email) {
                throw ValidationException("Email already registered");
            }
        }

        const std::string id = developer.id;
        developers_.emplace(id, std::move(developer));
        record("DEVELOPER_REGISTERED:" + id);
    }

    void verifyDeveloper(const std::string& developerId) {
        auto& developer = require(
            developers_,
            developerId,
            "developer"
        );

        if (developer.state == DeveloperState::Suspended) {
            throw StateException("Suspended developer cannot be verified");
        }

        developer.state = DeveloperState::Verified;
        record("DEVELOPER_VERIFIED:" + developerId);
    }

    void submitApplication(Application application) {
        validateText(application.id, "application ID");
        validateText(application.name, "application name");

        if (applications_.count(application.id)) {
            throw ValidationException("Duplicate application");
        }

        auto& developer = require(
            developers_,
            application.developerId,
            "developer"
        );

        require(products_, application.productId, "API product");

        if (developer.state != DeveloperState::Verified) {
            throw AuthorizationException(
                "Developer verification required"
            );
        }

        if (application.requestedScopes.empty()) {
            throw ValidationException("Application needs API scopes");
        }

        application.state = ApplicationState::Submitted;

        const std::string id = application.id;
        applications_.emplace(id, std::move(application));
        record("APPLICATION_SUBMITTED:" + id);
    }

    void approveApplication(
        const std::string& applicationId,
        const std::set<std::string>& scopes
    ) {
        auto& application = require(
            applications_,
            applicationId,
            "application"
        );

        if (application.state != ApplicationState::Submitted) {
            throw StateException("Application is not awaiting review");
        }

        if (scopes.empty()) {
            throw ValidationException("Approval scopes cannot be empty");
        }

        for (const auto& scope : scopes) {
            if (!application.requestedScopes.count(scope)) {
                throw AuthorizationException(
                    "Cannot approve an unrequested scope"
                );
            }
        }

        application.approvedScopes = scopes;
        application.state = ApplicationState::Approved;

        record("APPLICATION_APPROVED:" + applicationId);
    }

    void rejectApplication(const std::string& applicationId) {
        auto& application = require(
            applications_,
            applicationId,
            "application"
        );

        if (application.state != ApplicationState::Submitted) {
            throw StateException("Invalid application state");
        }

        application.state = ApplicationState::Rejected;
        record("APPLICATION_REJECTED:" + applicationId);
    }

    void createSubscription(Subscription subscription) {
        validateText(subscription.id, "subscription ID");

        if (subscriptions_.count(subscription.id)) {
            throw ValidationException("Duplicate subscription");
        }

        auto& application = require(
            applications_,
            subscription.applicationId,
            "application"
        );

        if (application.state != ApplicationState::Approved) {
            throw AuthorizationException(
                "Application must be approved"
            );
        }

        if (subscription.quota == 0 ||
            subscription.pricePerThousand < 0 ||
            !std::isfinite(subscription.pricePerThousand)) {
            throw ValidationException("Invalid subscription terms");
        }

        const std::string id = subscription.id;
        subscriptions_.emplace(id, std::move(subscription));
        record("SUBSCRIPTION_CREATED:" + id);
    }

    std::string issueCredential(
        const std::string& applicationId,
        const std::string& subscriptionId
    ) {
        auto& application = require(
            applications_,
            applicationId,
            "application"
        );

        auto& subscription = require(
            subscriptions_,
            subscriptionId,
            "subscription"
        );

        if (application.state != ApplicationState::Approved ||
            subscription.applicationId != applicationId ||
            subscription.state != SubscriptionState::Active) {
            throw AuthorizationException(
                "Invalid credential assignment"
            );
        }

        const std::string credential =
            "platform_key_" + applicationId + "_" +
            std::to_string(credentials_.size() + 1);

        credentials_[credential] = subscriptionId;

        record("CREDENTIAL_ISSUED:" + applicationId);

        return credential;
    }

    void revokeCredential(const std::string& credential) {
        const auto it = credentials_.find(credential);

        if (it == credentials_.end()) {
            throw ValidationException("Unknown credential");
        }

        credentials_.erase(it);
        record("CREDENTIAL_REVOKED");
    }

    UsageResult processRequest(
        const std::string& credential,
        const std::string& productId,
        const std::string& method,
        const std::string& endpointPath
    ) {
        if (state_ != PlatformState::Active) {
            return {
                ApiStatus::Unavailable,
                0,
                0.0,
                "Platform is unavailable"
            };
        }

        const auto credentialIt = credentials_.find(credential);

        if (credentialIt == credentials_.end()) {
            return {
                ApiStatus::Unauthorized,
                0,
                0.0,
                "Invalid credential"
            };
        }

        auto& subscription = subscriptions_.at(credentialIt->second);

        auto& application = require(
            applications_,
            subscription.applicationId,
            "application"
        );

        auto& product = require(products_, productId, "API product");

        if (application.state != ApplicationState::Approved ||
            subscription.state != SubscriptionState::Active) {
            return {
                ApiStatus::Unauthorized,
                0,
                0.0,
                "Application or subscription is inactive"
            };
        }

        if (application.productId != productId || !product.active) {
            return {
                ApiStatus::Unavailable,
                0,
                0.0,
                "API product unavailable or unauthorized"
            };
        }

        const ApiEndpoint* endpoint = product.findEndpoint(
            method,
            endpointPath
        );

        if (endpoint == nullptr) {
            return {
                ApiStatus::InvalidRequest,
                0,
                0.0,
                "Unknown endpoint"
            };
        }

        if (!application.approvedScopes.count(endpoint->scope)) {
            return {
                ApiStatus::Unauthorized,
                0,
                0.0,
                "Required scope not approved"
            };
        }

        const std::uint64_t cost = endpoint->quotaCost;

        // Validate all counters before committing usage.
        if (subscription.remaining() < cost ||
            globalUsage_ > globalQuota_ ||
            cost > globalQuota_ - globalUsage_) {
            return {
                ApiStatus::QuotaExceeded,
                0,
                0.0,
                "Quota exceeded"
            };
        }

        subscription.usage += cost;
        globalUsage_ += cost;
        application.totalRequests++;

        const double charge =
            static_cast<double>(cost) *
            subscription.pricePerThousand / 1000.0;

        record("API_REQUEST:" + application.id);

        return {
            ApiStatus::Success,
            cost,
            charge,
            "Request accepted"
        };
    }

    void addParticipant(Participant participant) {
        validateText(participant.id, "participant ID");

        if (!std::isfinite(participant.quality) ||
            participant.quality < 0 ||
            participant.quality > 1) {
            throw ValidationException("Invalid participant quality");
        }

        const auto duplicate = std::find_if(
            participants_.begin(),
            participants_.end(),
            [&](const Participant& existing) {
                return existing.id == participant.id;
            }
        );

        if (duplicate != participants_.end()) {
            throw ValidationException("Duplicate participant");
        }

        participants_.push_back(std::move(participant));
    }

    NetworkMetrics networkMetrics() const {
        return NetworkAnalyzer::evaluate(participants_);
    }

    void printReport() const {
        std::uint64_t applicationCount = applications_.size();
        std::uint64_t approvedCount = 0;
        double revenue = 0.0;

        for (const auto& [id, application] : applications_) {
            if (application.state == ApplicationState::Approved) {
                ++approvedCount;
            }
        }

        for (const auto& [id, subscription] : subscriptions_) {
            revenue += subscription.estimatedRevenue();
        }

        const NetworkMetrics network = networkMetrics();

        std::cout << "\nPLATFORM GOVERNANCE REPORT\n";
        std::cout << "Platform: " << name_ << '\n';
        std::cout << "Products: " << products_.size() << '\n';
        std::cout << "Developers: " << developers_.size() << '\n';
        std::cout << "Applications: " << applicationCount << '\n';
        std::cout << "Approved applications: " << approvedCount << '\n';
        std::cout << "Subscriptions: " << subscriptions_.size() << '\n';
        std::cout << "Global API usage: " << globalUsage_ << '\n';

        std::cout << std::fixed << std::setprecision(4);
        std::cout << "Estimated revenue: " << revenue << '\n';

        std::cout << "\nNETWORK METRICS\n";
        std::cout << "Providers: " << network.providers << '\n';
        std::cout << "Consumers: " << network.consumers << '\n';
        std::cout << "Direct value: " << network.directValue << '\n';
        std::cout << "Cross-side value: " << network.crossSideValue << '\n';
        std::cout << "Quality-adjusted value: "
                  << network.qualityAdjustedValue << '\n';

        std::cout << "Audit events: " << audit_.size() << '\n';
    }

    std::size_t auditCount() const {
        return audit_.size();
    }
};

// ============================================================
// INTEGRATION SCENARIO
// ============================================================

void runScenario() {
    PlatformEngine engine(
        "platform_enterprise",
        "Enterprise API Marketplace",
        100000
    );

    ApiProduct product{
        "commerce_api",
        "Commerce API",
        "v1",
        {
            {"/catalog", "GET", "catalog:read", 1},
            {"/orders", "POST", "orders:write", 3}
        },
        true
    };

    engine.registerProduct(product);

    engine.registerDeveloper({
        "developer_acme",
        "Acme Technologies",
        "api@acme.example",
        DeveloperState::Pending
    });

    engine.verifyDeveloper("developer_acme");

    Application application{
        "application_acme",
        "developer_acme",
        "commerce_api",
        "Acme Commerce Connector",
        {"catalog:read", "orders:write"},
        {},
        ApplicationState::Draft,
        0
    };

    engine.submitApplication(application);

    engine.approveApplication(
        "application_acme",
        {"catalog:read"}
    );

    engine.createSubscription({
        "subscription_acme",
        "application_acme",
        "enterprise",
        50000,
        0,
        2.50,
        SubscriptionState::Active
    });

    const std::string credential = engine.issueCredential(
        "application_acme",
        "subscription_acme"
    );

    UsageResult result = engine.processRequest(
        credential,
        "commerce_api",
        "GET",
        "/catalog"
    );

    std::cout << "API request: " << result.message << '\n';
    std::cout << "Consumed quota: " << result.consumed << '\n';
    std::cout << "Estimated charge: " << result.estimatedCharge << '\n';

    // A write request is rejected because its scope was not approved.
    UsageResult rejected = engine.processRequest(
        credential,
        "commerce_api",
        "POST",
        "/orders"
    );

    std::cout << "Restricted request: " << rejected.message << '\n';

    engine.addParticipant({
        "supplier_001",
        ParticipantRole::Provider,
        0.95
    });

    engine.addParticipant({
        "buyer_001",
        ParticipantRole::Consumer,
        0.90
    });

    engine.addParticipant({
        "supplier_002",
        ParticipantRole::Provider,
        0.88
    });

    engine.printReport();
}

// ============================================================
// TESTS
// ============================================================

void runTests() {
    if (NetworkAnalyzer::metcalfeValue(5) != 10.0) {
        throw std::runtime_error("Metcalfe calculation failed");
    }

    const auto metrics = NetworkAnalyzer::evaluate({
        {"p1", ParticipantRole::Provider, 1.0},
        {"p2", ParticipantRole::Provider, 0.8},
        {"c1", ParticipantRole::Consumer, 0.9}
    });

    if (metrics.providers != 2 || metrics.consumers != 1) {
        throw std::runtime_error("Participant classification failed");
    }

    if (metrics.crossSideValue != 2.0) {
        throw std::runtime_error("Cross-side calculation failed");
    }

    bool invalidRejected = false;

    try {
        PlatformEngine invalid("invalid", "Invalid", 0);
    } catch (const ValidationException&) {
        invalidRejected = true;
    }

    if (!invalidRejected) {
        throw std::runtime_error("Invalid quota was accepted");
    }

    std::cout << "\nC++17 TESTS PASSED\n";
}

} // namespace platform

int main() {
    try {
        platform::runScenario();
        platform::runTests();
    } catch (const std::exception& error) {
        std::cerr << "Execution failed: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
