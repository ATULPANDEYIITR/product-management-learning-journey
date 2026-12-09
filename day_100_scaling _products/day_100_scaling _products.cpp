
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

enum class RegionStatus {
    Active,
    Degraded,
    Offline
};

enum class DeploymentStatus {
    Planned,
    Deployed,
    RolledBack
};

enum class MergeDecision {
    Approved,
    Rejected,
    CapacityLimited
};

struct Region {
    string id;
    string country;
    string currency;
    string language;
    RegionStatus status;
    bool dataResidency;
};

struct Service {
    string name;
    int replicas;
    int minimumReplicas;
    int maximumReplicas;
    double capacityPerReplica;
    double targetUtilization;

    double capacity() const {
        return replicas * capacityPerReplica;
    }

    void validate() const {
        if (name.empty()) {
            throw invalid_argument("Service name is required");
        }

        if (
            minimumReplicas < 1 ||
            replicas < minimumReplicas ||
            replicas > maximumReplicas ||
            maximumReplicas < 1
        ) {
            throw invalid_argument("Invalid replica boundaries");
        }

        if (
            !isfinite(capacityPerReplica) ||
            capacityPerReplica <= 0 ||
            !isfinite(targetUtilization) ||
            targetUtilization <= 0 ||
            targetUtilization > 1
        ) {
            throw invalid_argument("Invalid capacity configuration");
        }
    }
};

struct ScalingResult {
    string service;
    int previousReplicas;
    int desiredReplicas;
    double demand;
    double capacity;
    double utilization;
    bool saturated;
    string reason;
};

struct SLO {
    double availabilityTarget;
    double latencyTargetMs;
    double errorBudget;

    void validate() const {
        if (
            availabilityTarget <= 0 ||
            availabilityTarget > 100 ||
            latencyTargetMs <= 0 ||
            errorBudget < 0 ||
            errorBudget >= 1
        ) {
            throw invalid_argument("Invalid SLO configuration");
        }
    }
};

struct RequestSample {
    double latencyMs;
    bool successful;
};

class DemandForecaster {
private:
    vector<double> observations;

public:
    void record(double demand) {
        if (!isfinite(demand) || demand < 0) {
            throw invalid_argument("Invalid demand");
        }

        observations.push_back(demand);

        if (observations.size() > 1000) {
            observations.erase(observations.begin());
        }
    }

    double forecast() const {
        if (observations.empty()) return 0;

        size_t start = observations.size() > 5
            ? observations.size() - 5
            : 0;

        double weightedSum = 0;
        double totalWeight = 0;

        for (size_t i = start; i < observations.size(); ++i) {
            double weight = static_cast<double>(i - start + 1);
            weightedSum += observations[i] * weight;
            totalWeight += weight;
        }

        return ceil(weightedSum / totalWeight);
    }
};

class ScalingEngine {
private:
    map<string, Service> services;

public:
    void addService(const Service& service) {
        service.validate();

        if (services.count(service.name)) {
            throw invalid_argument("Duplicate service");
        }

        services.emplace(service.name, service);
    }

    ScalingResult scale(const string& name, double demand) {
        if (!isfinite(demand) || demand < 0) {
            throw invalid_argument("Demand must be nonnegative");
        }

        auto iterator = services.find(name);

        if (iterator == services.end()) {
            throw invalid_argument("Unknown service");
        }

        Service& service = iterator->second;

        int previous = service.replicas;

        double targetCapacity =
            service.capacityPerReplica * service.targetUtilization;

        int required = static_cast<int>(
            ceil(demand / targetCapacity)
        );

        int desired = clamp(
            required,
            service.minimumReplicas,
            service.maximumReplicas
        );

        service.replicas = desired;

        double capacity = service.capacity();
        double utilization = capacity > 0
            ? demand / capacity * 100
            : 0;

        bool saturated = demand > capacity;

        string reason;

        if (saturated) {
            reason = "Maximum capacity exceeded";
        } else if (desired > previous) {
            reason = "Scale out";
        } else if (desired < previous) {
            reason = "Scale in";
        } else {
            reason = "Maintain";
        }

        return {
            name,
            previous,
            desired,
            demand,
            capacity,
            utilization,
            saturated,
            reason
        };
    }

    const map<string, Service>& getServices() const {
        return services;
    }
};

class RegionalInfrastructure {
private:
    map<string, Region> regions;

public:
    void registerRegion(const Region& region) {
        if (
            region.id.empty() ||
            region.country.empty() ||
            region.currency.empty() ||
            region.language.empty()
        ) {
            throw invalid_argument("Incomplete regional configuration");
        }

        if (regions.count(region.id)) {
            throw invalid_argument("Duplicate region");
        }

        regions.emplace(region.id, region);
    }

    bool canDeploy(const string& regionId) const {
        auto iterator = regions.find(regionId);

        return iterator != regions.end() &&
            iterator->second.status == RegionStatus::Active;
    }

    size_t activeRegions() const {
        return count_if(
            regions.begin(),
            regions.end(),
            [](const auto& entry) {
                return entry.second.status == RegionStatus::Active;
            }
        );
    }

    const Region& getRegion(const string& id) const {
        auto iterator = regions.find(id);

        if (iterator == regions.end()) {
            throw invalid_argument("Region not found");
        }

        return iterator->second;
    }
};

class DeploymentManager {
private:
    map<string, DeploymentStatus> deployments;

public:
    DeploymentStatus deploy(
        const string& service,
        const string& region,
        const RegionalInfrastructure& infrastructure,
        bool healthCheck
    ) {
        if (service.empty()) {
            throw invalid_argument("Service is required");
        }

        if (!infrastructure.canDeploy(region)) {
            throw runtime_error("Target region unavailable");
        }

        if (!healthCheck) {
            deployments[service] = DeploymentStatus::RolledBack;
            return DeploymentStatus::RolledBack;
        }

        deployments[service] = DeploymentStatus::Deployed;
        return DeploymentStatus::Deployed;
    }

    void rollback(const string& service) {
        if (!deployments.count(service)) {
            throw invalid_argument("Deployment not found");
        }

        deployments[service] = DeploymentStatus::RolledBack;
    }

    const map<string, DeploymentStatus>& all() const {
        return deployments;
    }
};

class ReliabilityMonitor {
private:
    SLO slo;
    vector<RequestSample> samples;

public:
    explicit ReliabilityMonitor(SLO configuration) : slo(configuration) {
        slo.validate();
    }

    void record(double latency, bool successful) {
        if (!isfinite(latency) || latency < 0) {
            throw invalid_argument("Invalid latency");
        }

        samples.push_back({latency, successful});
    }

    double availability() const {
        if (samples.empty()) return 100.0;

        size_t successful = count_if(
            samples.begin(),
            samples.end(),
            [](const RequestSample& sample) {
                return sample.successful;
            }
        );

        return static_cast<double>(successful) /
            samples.size() * 100;
    }

    double p95() const {
        if (samples.empty()) return 0;

        vector<double> values;

        for (const auto& sample : samples) {
            values.push_back(sample.latencyMs);
        }

        sort(values.begin(), values.end());

        size_t index = static_cast<size_t>(
            ceil(values.size() * 0.95)
        ) - 1;

        return values[index];
    }

    bool healthy() const {
        return availability() >= slo.availabilityTarget &&
            p95() <= slo.latencyTargetMs;
    }

    double errorRate() const {
        return 1.0 - availability() / 100.0;
    }
};

class BudgetController {
private:
    double monthlyBudget;
    double monthlySpend;

public:
    BudgetController(double budget, double spend)
        : monthlyBudget(budget), monthlySpend(spend) {
        if (
            !isfinite(budget) ||
            !isfinite(spend) ||
            budget <= 0 ||
            spend < 0
        ) {
            throw invalid_argument("Invalid budget");
        }
    }

    double projectedCost(
        const map<string, Service>& services,
        double hourlyCost = 0.08,
        int hours = 730
    ) const {
        if (hourlyCost < 0 || hours <= 0) {
            throw invalid_argument("Invalid cost parameters");
        }

        int totalReplicas = 0;

        for (const auto& entry : services) {
            totalReplicas += entry.second.replicas;
        }

        return monthlySpend +
            totalReplicas * hourlyCost * hours;
    }

    bool withinBudget(
        const map<string, Service>& services
    ) const {
        return projectedCost(services) <= monthlyBudget;
    }
};

class Organization {
private:
    map<string, string> ownership;

public:
    void assign(const string& domain, const string& team) {
        static const set<string> validDomains = {
            "infrastructure",
            "operations",
            "product",
            "security",
            "reliability",
            "localization"
        };

        if (!validDomains.count(domain) || team.empty()) {
            throw invalid_argument("Invalid ownership assignment");
        }

        ownership[domain] = team;
    }

    string owner(const string& domain) const {
        auto iterator = ownership.find(domain);

        if (iterator == ownership.end()) {
            throw invalid_argument("Unassigned responsibility");
        }

        return iterator->second;
    }
};

class ProductPlatform {
private:
    string productName;
    ScalingEngine scaling;
    RegionalInfrastructure infrastructure;
    DeploymentManager deployment;
    ReliabilityMonitor reliability;
    Organization organization;
    BudgetController budget;
    map<string, DemandForecaster> forecasters;

public:
    ProductPlatform()
        : productName("Global Commerce Platform"),
          reliability({99.9, 500, 0.001}),
          budget(15000, 2500) {

        scaling.addService({
            "api", 3, 2, 20, 1000, 0.70
        });

        scaling.addService({
            "worker", 2, 1, 12, 500, 0.70
        });

        scaling.addService({
            "database", 2, 2, 8, 1500, 0.65
        });

        infrastructure.registerRegion({
            "india", "India", "INR", "en-IN",
            RegionStatus::Active, true
        });

        infrastructure.registerRegion({
            "europe", "Germany", "EUR", "de-DE",
            RegionStatus::Active, false
        });

        infrastructure.registerRegion({
            "us", "United States", "USD", "en-US",
            RegionStatus::Active, false
        });

        organization.assign("infrastructure", "Platform Engineering");
        organization.assign("operations", "Operations Team");
        organization.assign("security", "Security Engineering");
        organization.assign("reliability", "SRE");
        organization.assign("localization", "Regional Product Teams");
        organization.assign("product", "Product Management");
    }

    void run() {
        cout << "\nPRODUCT: " << productName << "\n";

        vector<double> demandSamples = {
            1200, 3500, 8500, 14000, 2500
        };

        for (double demand : demandSamples) {
            forecasters["api"].record(demand);

            double forecast = forecasters["api"].forecast();

            ScalingResult result = scaling.scale(
                "api",
                forecast
            );

            cout << "\nService: " << result.service
                 << "\nDemand: " << result.demand
                 << "\nPrevious replicas: " << result.previousReplicas
                 << "\nDesired replicas: " << result.desiredReplicas
                 << "\nCapacity: " << result.capacity
                 << "\nUtilization: " << fixed << setprecision(2)
                 << result.utilization << "%"
                 << "\nDecision: " << result.reason
                 << "\n";
        }

        vector<RequestSample> requests = {
            {120, true},
            {180, true},
            {650, false},
            {200, true},
            {300, true}
        };

        for (const auto& request : requests) {
            reliability.record(
                request.latencyMs,
                request.successful
            );
        }

        DeploymentStatus status = deployment.deploy(
            "api",
            "india",
            infrastructure,
            true
        );

        cout << "\nDEPLOYMENT: "
             << (status == DeploymentStatus::Deployed
                    ? "DEPLOYED"
                    : "ROLLED BACK")
             << "\n";

        cout << "\nREGIONAL INFRASTRUCTURE\n"
             << "Active regions: "
             << infrastructure.activeRegions()
             << "\n";

        cout << "\nRELIABILITY\n"
             << "Availability: "
             << reliability.availability()
             << "%\n"
             << "P95 latency: "
             << reliability.p95()
             << " ms\n"
             << "Error rate: "
             << reliability.errorRate() * 100
             << "%\n"
             << "SLO: "
             << (reliability.healthy() ? "HEALTHY" : "BREACHED")
             << "\n";

        cout << "\nFINANCIAL CONTROL\n"
             << "Projected monthly spend: "
             << budget.projectedCost(scaling.getServices())
             << "\n"
             << "Within budget: "
             << (budget.withinBudget(scaling.getServices())
                    ? "YES"
                    : "NO")
             << "\n";

        cout << "\nORGANIZATIONAL ACCOUNTABILITY\n";

        for (const string& domain : {
            "infrastructure",
            "operations",
            "product",
            "security",
            "reliability",
            "localization"
        }) {
            cout << domain << ": "
                 << organization.owner(domain)
                 << "\n";
        }
    }
};

int main() {
    try {
        ProductPlatform platform;
        platform.run();
        return 0;
    } catch (const exception& error) {
        cerr << "PRODUCT SCALING FAILURE: "
             << error.what() << "\n";
        return 1;
    }
}
