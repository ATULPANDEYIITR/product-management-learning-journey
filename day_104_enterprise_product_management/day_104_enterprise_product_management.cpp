#include <algorithm>
#include <array>
#include <ctime>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>
#include <random>

using namespace std;

enum class Role {
    ADMIN,
    PRODUCT_MANAGER,
    SECURITY_OFFICER,
    COMPLIANCE_OFFICER,
    DEVELOPER,
    VIEWER
};

enum class Classification {
    PUBLIC,
    INTERNAL,
    CONFIDENTIAL,
    RESTRICTED
};

enum class Status {
    DRAFT,
    UNDER_REVIEW,
    APPROVED,
    IMPLEMENTED,
    REJECTED
};

string toString(Role role) {
    static const map<Role, string> values = {
        {Role::ADMIN, "ADMIN"},
        {Role::PRODUCT_MANAGER, "PRODUCT_MANAGER"},
        {Role::SECURITY_OFFICER, "SECURITY_OFFICER"},
        {Role::COMPLIANCE_OFFICER, "COMPLIANCE_OFFICER"},
        {Role::DEVELOPER, "DEVELOPER"},
        {Role::VIEWER, "VIEWER"}
    };
    return values.at(role);
}

string toString(Classification classification) {
    static const map<Classification, string> values = {
        {Classification::PUBLIC, "PUBLIC"},
        {Classification::INTERNAL, "INTERNAL"},
        {Classification::CONFIDENTIAL, "CONFIDENTIAL"},
        {Classification::RESTRICTED, "RESTRICTED"}
    };
    return values.at(classification);
}

string toString(Status status) {
    static const map<Status, string> values = {
        {Status::DRAFT, "DRAFT"},
        {Status::UNDER_REVIEW, "UNDER_REVIEW"},
        {Status::APPROVED, "APPROVED"},
        {Status::IMPLEMENTED, "IMPLEMENTED"},
        {Status::REJECTED, "REJECTED"}
    };
    return values.at(status);
}

class GovernanceError : public runtime_error {
public:
    explicit GovernanceError(const string& message)
        : runtime_error(message) {}
};

struct User {
    string id;
    string name;
    Role role;
    bool active = true;
};

struct Requirement {
    string id;
    string title;
    string description;
    string ownerId;
    Classification classification;
    Status status = Status::DRAFT;
    int priority;
    vector<string> compliance;
    int version = 1;
    string createdAt;
};

struct Integration {
    string id;
    string name;
    string endpoint;
    string ownerId;
    bool active = true;
};

struct AuditEvent {
    string id;
    string actorId;
    string action;
    string resource;
    string timestamp;
};

class EnterpriseProductManager {
private:
    map<string, User> users;
    map<string, Requirement> requirements;
    map<string, Integration> integrations;
    vector<AuditEvent> auditLog;

    const set<string> frameworks = {
        "ISO27001", "SOC2", "GDPR", "NIST", "HIPAA", "PCI_DSS"
    };

    static string generateId() {
        static random_device rd;
        static mt19937_64 generator(rd());
        static uniform_int_distribution<unsigned long long> distribution;

        ostringstream output;
        output << hex << setfill('0')
               << setw(16) << distribution(generator)
               << setw(16) << distribution(generator);
        return output.str();
    }

    static string timestamp() {
        time_t now = time(nullptr);
        tm utc{};

#ifdef _WIN32
        gmtime_s(&utc, &now);
#else
        gmtime_r(&now, &utc);
#endif

        ostringstream output;
        output << put_time(&utc, "%Y-%m-%dT%H:%M:%SZ");
        return output.str();
    }

    void audit(const User& actor, const string& action,
               const string& resource) {
        auditLog.push_back({
            generateId(), actor.id, action, resource, timestamp()
        });
    }

    void authorize(const User& actor, const string& permission) const {
        auto it = users.find(actor.id);

        if (it == users.end() || !actor.active ||
            !it->second.active || it->second.role != actor.role) {
            throw GovernanceError("Invalid or inactive user.");
        }

        static const map<Role, set<string>> permissions = {
            {Role::ADMIN, {"*"}},
            {Role::PRODUCT_MANAGER, {
                "requirement.create", "requirement.update",
                "requirement.submit", "requirement.approve",
                "integration.create", "requirement.read"
            }},
            {Role::SECURITY_OFFICER, {
                "requirement.read", "requirement.security",
                "integration.create"
            }},
            {Role::COMPLIANCE_OFFICER, {
                "requirement.read", "requirement.compliance",
                "requirement.approve"
            }},
            {Role::DEVELOPER, {
                "requirement.read", "requirement.implement"
            }},
            {Role::VIEWER, {"requirement.read"}}
        };

        const auto& allowed = permissions.at(actor.role);

        if (!allowed.count("*") && !allowed.count(permission)) {
            throw GovernanceError(
                "Access denied for " + toString(actor.role) +
                " on " + permission
            );
        }
    }

    Requirement& findRequirement(const string& id) {
        auto it = requirements.find(id);

        if (it == requirements.end()) {
            throw GovernanceError("Requirement not found.");
        }

        return it->second;
    }

    static void validateText(const string& value, size_t maximum,
                             const string& field) {
        if (value.empty() || value.size() > maximum ||
            value.find_first_not_of(" \t\n\r") == string::npos) {
            throw invalid_argument("Invalid " + field + ".");
        }
    }

    void validateFrameworks(const vector<string>& values) const {
        if (values.size() > 20) {
            throw invalid_argument("Too many compliance frameworks.");
        }

        set<string> unique;

        for (const auto& value : values) {
            if (!frameworks.count(value)) {
                throw invalid_argument("Unsupported framework: " + value);
            }

            if (!unique.insert(value).second) {
                throw invalid_argument("Duplicate framework: " + value);
            }
        }
    }

    static bool validHttpsEndpoint(const string& endpoint) {
        if (endpoint.size() > 2048 ||
            endpoint.rfind("https://", 0) != 0) {
            return false;
        }

        if (endpoint.find_first_of(" \r\n\t") != string::npos) {
            return false;
        }

        string host = endpoint.substr(8);
        size_t slash = host.find('/');
        if (slash != string::npos) {
            host = host.substr(0, slash);
        }

        size_t colon = host.find(':');
        if (colon != string::npos) {
            string port = host.substr(colon + 1);

            if (port.empty() ||
                !all_of(port.begin(), port.end(), ::isdigit)) {
                return false;
            }

            try {
                int number = stoi(port);
                if (number < 1 || number > 65535) return false;
            } catch (...) {
                return false;
            }

            host = host.substr(0, colon);
        }

        if (host.empty() || host.find('.') == string::npos ||
            host == "localhost") {
            return false;
        }

        return all_of(host.begin(), host.end(), [](unsigned char c) {
            return isalnum(c) || c == '.' || c == '-';
        });
    }

public:
    User registerUser(const string& name, Role role) {
        validateText(name, 100, "user name");

        User user{generateId(), name, role, true};
        users.emplace(user.id, user);
        audit(user, "USER_REGISTERED", user.id);
        return user;
    }

    Requirement createRequirement(
        const User& actor,
        const string& title,
        const string& description,
        int priority,
        Classification classification,
        const vector<string>& compliance
    ) {
        authorize(actor, "requirement.create");
        validateText(title, 200, "title");
        validateText(description, 5000, "description");

        if (priority < 1 || priority > 5) {
            throw invalid_argument("Priority must be between 1 and 5.");
        }

        validateFrameworks(compliance);

        Requirement requirement{
            generateId(),
            title,
            description,
            actor.id,
            classification,
            Status::DRAFT,
            priority,
            compliance,
            1,
            timestamp()
        };

        requirements.emplace(requirement.id, requirement);
        audit(actor, "REQUIREMENT_CREATED", requirement.id);
        return requirement;
    }

    void updateRequirement(
        const User& actor, const string& id,
        const string& title, const string& description, int priority
    ) {
        authorize(actor, "requirement.update");
        Requirement& requirement = findRequirement(id);

        if (actor.role != Role::ADMIN && requirement.ownerId != actor.id) {
            throw GovernanceError("Only owner or administrator can update.");
        }

        if (requirement.status != Status::DRAFT &&
            requirement.status != Status::REJECTED) {
            throw GovernanceError("Requirement is not editable.");
        }

        validateText(title, 200, "title");
        validateText(description, 5000, "description");

        if (priority < 1 || priority > 5) {
            throw invalid_argument("Invalid priority.");
        }

        requirement.title = title;
        requirement.description = description;
        requirement.priority = priority;
        ++requirement.version;

        audit(actor, "REQUIREMENT_UPDATED", id);
    }

    void submitRequirement(const User& actor, const string& id) {
        authorize(actor, "requirement.submit");
        Requirement& requirement = findRequirement(id);

        if (actor.role != Role::ADMIN && requirement.ownerId != actor.id) {
            throw GovernanceError("Only owner can submit.");
        }

        if (requirement.status != Status::DRAFT &&
            requirement.status != Status::REJECTED) {
            throw GovernanceError("Invalid submission state.");
        }

        requirement.status = Status::UNDER_REVIEW;
        ++requirement.version;
        audit(actor, "REQUIREMENT_SUBMITTED", id);
    }

    void approveRequirement(const User& actor, const string& id) {
        authorize(actor, "requirement.approve");
        Requirement& requirement = findRequirement(id);

        if (actor.role != Role::ADMIN && requirement.ownerId == actor.id) {
            throw GovernanceError("Owners cannot approve their own requirements.");
        }

        if (requirement.status != Status::UNDER_REVIEW) {
            throw GovernanceError("Requirement must be under review.");
        }

        requirement.status = Status::APPROVED;
        ++requirement.version;
        audit(actor, "REQUIREMENT_APPROVED", id);
    }

    void changeClassification(
        const User& actor, const string& id,
        Classification classification
    ) {
        authorize(actor, "requirement.security");
        Requirement& requirement = findRequirement(id);

        requirement.classification = classification;
        ++requirement.version;

        audit(actor, "CLASSIFICATION_CHANGED", id);
    }

    void mapCompliance(
        const User& actor, const string& id,
        const vector<string>& frameworks
    ) {
        authorize(actor, "requirement.compliance");
        validateFrameworks(frameworks);

        Requirement& requirement = findRequirement(id);
        requirement.compliance = frameworks;
        ++requirement.version;

        audit(actor, "COMPLIANCE_MAPPED", id);
    }

    void implementRequirement(const User& actor, const string& id) {
        authorize(actor, "requirement.implement");
        Requirement& requirement = findRequirement(id);

        if (requirement.status != Status::APPROVED) {
            throw GovernanceError("Only approved requirements can be implemented.");
        }

        requirement.status = Status::IMPLEMENTED;
        ++requirement.version;

        audit(actor, "REQUIREMENT_IMPLEMENTED", id);
    }

    Integration registerIntegration(
        const User& actor, const string& name, const string& endpoint
    ) {
        authorize(actor, "integration.create");
        validateText(name, 100, "integration name");

        if (!validHttpsEndpoint(endpoint)) {
            throw invalid_argument("Invalid HTTPS integration endpoint.");
        }

        Integration integration{
            generateId(), name, endpoint, actor.id, true
        };

        integrations.emplace(integration.id, integration);
        audit(actor, "INTEGRATION_REGISTERED", integration.id);

        return integration;
    }

    Requirement getRequirement(const User& actor, const string& id) const {
        authorize(actor, "requirement.read");

        auto it = requirements.find(id);
        if (it == requirements.end()) {
            throw GovernanceError("Requirement not found.");
        }

        static const map<Classification, int> clearance = {
            {Classification::PUBLIC, 1},
            {Classification::INTERNAL, 2},
            {Classification::CONFIDENTIAL, 3},
            {Classification::RESTRICTED, 4}
        };

        static const map<Role, int> roleClearance = {
            {Role::ADMIN, 4},
            {Role::PRODUCT_MANAGER, 3},
            {Role::SECURITY_OFFICER, 4},
            {Role::COMPLIANCE_OFFICER, 3},
            {Role::DEVELOPER, 2},
            {Role::VIEWER, 1}
        };

        if (roleClearance.at(actor.role) <
            clearance.at(it->second.classification)) {
            throw GovernanceError("Insufficient security clearance.");
        }

        return it->second;
    }

    void printReport(const User& actor) const {
        authorize(actor, "requirement.read");

        map<Status, int> distribution;

        for (const auto& [id, requirement] : requirements) {
            ++distribution[requirement.status];
        }

        cout << "\nENTERPRISE PRODUCT MANAGEMENT REPORT\n";
        cout << "------------------------------------\n";
        cout << "Requirements: " << requirements.size() << '\n';
        cout << "Integrations: " << integrations.size() << '\n';
        cout << "Audit events: " << auditLog.size() << '\n';

        for (Status status : {
            Status::DRAFT, Status::UNDER_REVIEW, Status::APPROVED,
            Status::IMPLEMENTED, Status::REJECTED
        }) {
            cout << toString(status) << ": " << distribution[status] << '\n';
        }
    }

    void printAuditLog(const User& actor) const {
        authorize(actor, "requirement.read");

        cout << "\nAUDIT HISTORY\n";

        for (const auto& event : auditLog) {
            cout << event.timestamp << " | "
                 << event.actorId << " | "
                 << event.action << " | "
                 << event.resource << '\n';
        }
    }
};

int main() {
    try {
        EnterpriseProductManager manager;

        User admin = manager.registerUser(
            "Enterprise Administrator", Role::ADMIN
        );

        User product = manager.registerUser(
            "Product Manager", Role::PRODUCT_MANAGER
        );

        User security = manager.registerUser(
            "Security Officer", Role::SECURITY_OFFICER
        );

        User compliance = manager.registerUser(
            "Compliance Officer", Role::COMPLIANCE_OFFICER
        );

        User developer = manager.registerUser(
            "Developer", Role::DEVELOPER
        );

        Requirement requirement = manager.createRequirement(
            product,
            "Centralized Identity Management",
            "Implement enterprise SSO, MFA, identity auditing and access controls.",
            5,
            Classification::CONFIDENTIAL,
            {"ISO27001", "SOC2", "GDPR"}
        );

        manager.submitRequirement(product, requirement.id);
        manager.approveRequirement(security, requirement.id);
        manager.implementRequirement(developer, requirement.id);

        manager.mapCompliance(
            compliance, requirement.id,
            {"ISO27001", "SOC2", "GDPR", "NIST"}
        );

        manager.registerIntegration(
            admin,
            "Enterprise Identity Provider",
            "https://identity.example.com/api/v1"
        );

        Requirement result = manager.getRequirement(admin, requirement.id);

        cout << "REQUIREMENT DETAILS\n";
        cout << "ID: " << result.id << '\n';
        cout << "Title: " << result.title << '\n';
        cout << "Owner: " << result.ownerId << '\n';
        cout << "Classification: "
             << toString(result.classification) << '\n';
        cout << "Status: " << toString(result.status) << '\n';
        cout << "Priority: " << result.priority << '\n';
        cout << "Version: " << result.version << '\n';

        cout << "Compliance: ";
        for (const auto& framework : result.compliance) {
            cout << framework << ' ';
        }
        cout << '\n';

        manager.printReport(admin);
        manager.printAuditLog(admin);

    } catch (const exception& error) {
        cerr << "ERROR: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
