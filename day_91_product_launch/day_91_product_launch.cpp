#include <algorithm>
#include <chrono>
#include <ctime>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

class LaunchException : public runtime_error {
public:
    explicit LaunchException(const string& message)
        : runtime_error(message) {}
};

enum class LaunchState {
    Planning,
    InProgress,
    Ready,
    Approved,
    Launched,
    Paused,
    Cancelled,
    RolledBack
};

enum class TaskState {
    Pending,
    Running,
    Completed,
    Blocked
};

enum class ReviewStatus {
    Pending,
    Passed,
    Failed
};

enum class RiskSeverity {
    Low,
    Medium,
    High,
    Critical
};

string toString(LaunchState state) {
    switch (state) {
        case LaunchState::Planning: return "PLANNING";
        case LaunchState::InProgress: return "IN_PROGRESS";
        case LaunchState::Ready: return "READY";
        case LaunchState::Approved: return "APPROVED";
        case LaunchState::Launched: return "LAUNCHED";
        case LaunchState::Paused: return "PAUSED";
        case LaunchState::Cancelled: return "CANCELLED";
        case LaunchState::RolledBack: return "ROLLED_BACK";
    }
    return "UNKNOWN";
}

string toString(TaskState state) {
    switch (state) {
        case TaskState::Pending: return "PENDING";
        case TaskState::Running: return "RUNNING";
        case TaskState::Completed: return "COMPLETED";
        case TaskState::Blocked: return "BLOCKED";
    }
    return "UNKNOWN";
}

string toString(RiskSeverity severity) {
    switch (severity) {
        case RiskSeverity::Low: return "LOW";
        case RiskSeverity::Medium: return "MEDIUM";
        case RiskSeverity::High: return "HIGH";
        case RiskSeverity::Critical: return "CRITICAL";
    }
    return "UNKNOWN";
}

struct Stakeholder {
    string id;
    string name;
    string department;
    string email;
    bool authorized = false;
};

struct Task {
    string id;
    string name;
    string ownerId;
    string department;
    set<string> dependencies;
    int priority = 3;
    TaskState state = TaskState::Pending;
};

struct Risk {
    string id;
    string description;
    string ownerId;
    string mitigation;
    int probability;
    int impact;
    bool resolved = false;

    int score() const {
        return probability * impact;
    }

    RiskSeverity severity() const {
        int value = score();

        if (value >= 20) return RiskSeverity::Critical;
        if (value >= 12) return RiskSeverity::High;
        if (value >= 6) return RiskSeverity::Medium;

        return RiskSeverity::Low;
    }
};

struct ReadinessGate {
    string id;
    string name;
    bool mandatory = true;
    ReviewStatus status = ReviewStatus::Pending;
    string evidence;
    string evaluator;
};

struct LaunchPolicy {
    bool requireAllTasksCompleted = true;
    bool blockHighRisks = true;
    bool requireMandatoryGates = true;
    bool requireAuthorizedApproval = true;
    bool requireReleaseDate = true;
};

struct ReadinessResult {
    bool ready = false;
    vector<string> incompleteTasks;
    vector<string> unresolvedHighRisks;
    vector<string> failedGates;
};

class ProductLaunchEngine {
private:
    string productName;
    string market;
    string strategy;
    string releaseDate;

    LaunchState state = LaunchState::Planning;
    LaunchPolicy policy;

    map<string, Stakeholder> stakeholders;
    map<string, Task> tasks;
    map<string, Risk> risks;
    map<string, ReadinessGate> gates;

    vector<string> eventLog;

    void record(const string& event) {
        eventLog.push_back(event);
        cout << "[EVENT] " << event << '\n';
    }

    void requireState(initializer_list<LaunchState> allowed) const {
        if (find(allowed.begin(), allowed.end(), state) == allowed.end()) {
            throw LaunchException(
                "Invalid operation for state " + toString(state)
            );
        }
    }

    static bool validText(const string& value) {
        return !value.empty() &&
            value.find_first_not_of(" \t\n\r") != string::npos;
    }

    bool releaseDateReached() const {
        if (releaseDate.empty()) return true;

        time_t now = time(nullptr);
        tm current{};

#ifdef _WIN32
        localtime_s(&current, &now);
#else
        localtime_r(&now, &current);
#endif

        ostringstream dateStream;
        dateStream << put_time(&current, "%Y-%m-%d");

        return dateStream.str() >= releaseDate;
    }

public:
    ProductLaunchEngine(
        string product,
        string targetMarket,
        string release,
        string launchStrategy,
        LaunchPolicy launchPolicy = {}
    )
        : productName(move(product)),
          market(move(targetMarket)),
          strategy(move(launchStrategy)),
          releaseDate(move(release)),
          policy(launchPolicy) {

        if (!validText(productName) ||
            !validText(market) ||
            !validText(strategy)) {
            throw LaunchException("Invalid launch configuration.");
        }

        if (!releaseDate.empty()) {
            tm parsed{};
            istringstream input(releaseDate);
            input >> get_time(&parsed, "%Y-%m-%d");

            if (input.fail()) {
                throw LaunchException("Invalid release date.");
            }

            ostringstream normalized;
            normalized << put_time(&parsed, "%Y-%m-%d");

            if (normalized.str() != releaseDate) {
                throw LaunchException("Invalid calendar release date.");
            }
        }
    }

    void addStakeholder(const Stakeholder& stakeholder) {
        if (!validText(stakeholder.id) ||
            !validText(stakeholder.name) ||
            !validText(stakeholder.department) ||
            stakeholder.email.find('@') == string::npos) {
            throw LaunchException("Invalid stakeholder information.");
        }

        if (stakeholders.count(stakeholder.id)) {
            throw LaunchException("Duplicate stakeholder.");
        }

        stakeholders.emplace(stakeholder.id, stakeholder);
        record("STAKEHOLDER_ADDED: " + stakeholder.name);
    }

    void addTask(const Task& task) {
        requireState({LaunchState::Planning, LaunchState::InProgress});

        if (!validText(task.id) || !validText(task.name)) {
            throw LaunchException("Task identifiers and names are required.");
        }

        if (task.priority < 1 || task.priority > 5) {
            throw LaunchException("Priority must be between 1 and 5.");
        }

        if (stakeholders.count(task.ownerId) == 0) {
            throw LaunchException("Task owner does not exist.");
        }

        if (tasks.count(task.id)) {
            throw LaunchException("Duplicate task.");
        }

        tasks.emplace(task.id, task);

        try {
            executionOrder();
        } catch (...) {
            tasks.erase(task.id);
            throw;
        }

        record("TASK_ADDED: " + task.name);
    }

    vector<string> executionOrder() const {
        map<string, int> indegree;
        map<string, vector<string>> graph;

        for (const auto& entry : tasks) {
            indegree[entry.first] = 0;
        }

        for (const auto& entry : tasks) {
            const Task& task = entry.second;

            for (const string& dependency : task.dependencies) {
                if (tasks.count(dependency) == 0) {
                    throw LaunchException(
                        "Unknown dependency: " + dependency
                    );
                }

                if (dependency == task.id) {
                    throw LaunchException("Self dependency detected.");
                }

                graph[dependency].push_back(task.id);
                ++indegree[task.id];
            }
        }

        // Ordered set gives deterministic topological execution.
        set<string> ready;

        for (const auto& entry : indegree) {
            if (entry.second == 0) {
                ready.insert(entry.first);
            }
        }

        vector<string> result;

        while (!ready.empty()) {
            string current = *ready.begin();
            ready.erase(ready.begin());

            result.push_back(current);

            for (const string& dependent : graph[current]) {
                --indegree[dependent];

                if (indegree[dependent] == 0) {
                    ready.insert(dependent);
                }
            }
        }

        if (result.size() != tasks.size()) {
            throw LaunchException("Circular dependency detected.");
        }

        return result;
    }

    void startTask(const string& id) {
        requireState({LaunchState::Planning, LaunchState::InProgress});

        auto iterator = tasks.find(id);

        if (iterator == tasks.end()) {
            throw LaunchException("Unknown task.");
        }

        Task& task = iterator->second;

        if (task.state == TaskState::Completed) {
            throw LaunchException("Completed task cannot be restarted.");
        }

        for (const string& dependency : task.dependencies) {
            if (tasks.at(dependency).state != TaskState::Completed) {
                task.state = TaskState::Blocked;
                throw LaunchException(
                    "Incomplete dependency: " + dependency
                );
            }
        }

        task.state = TaskState::Running;
        state = LaunchState::InProgress;
        record("TASK_STARTED: " + task.name);
    }

    void completeTask(const string& id) {
        requireState({LaunchState::InProgress, LaunchState::Planning});

        auto iterator = tasks.find(id);

        if (iterator == tasks.end()) {
            throw LaunchException("Unknown task.");
        }

        Task& task = iterator->second;

        if (task.state != TaskState::Running) {
            throw LaunchException("Task must be running before completion.");
        }

        for (const string& dependency : task.dependencies) {
            if (tasks.at(dependency).state != TaskState::Completed) {
                throw LaunchException("Dependency completion check failed.");
            }
        }

        task.state = TaskState::Completed;
        record("TASK_COMPLETED: " + task.name);
    }

    void addRisk(const Risk& risk) {
        if (!validText(risk.id) ||
            !validText(risk.description) ||
            !validText(risk.mitigation)) {
            throw LaunchException("Invalid risk information.");
        }

        if (risk.probability < 1 || risk.probability > 5 ||
            risk.impact < 1 || risk.impact > 5) {
            throw LaunchException("Risk scores must be between 1 and 5.");
        }

        if (stakeholders.count(risk.ownerId) == 0) {
            throw LaunchException("Risk owner does not exist.");
        }

        if (risks.count(risk.id)) {
            throw LaunchException("Duplicate risk.");
        }

        risks.emplace(risk.id, risk);
        record("RISK_ADDED: " + risk.description);
    }

    void resolveRisk(const string& id, const string& resolution) {
        auto iterator = risks.find(id);

        if (iterator == risks.end()) {
            throw LaunchException("Unknown risk.");
        }

        if (!validText(resolution)) {
            throw LaunchException("Risk resolution is required.");
        }

        iterator->second.resolved = true;
        record("RISK_RESOLVED: " + id + " - " + resolution);
    }

    void addGate(const ReadinessGate& gate) {
        if (!validText(gate.id) || !validText(gate.name)) {
            throw LaunchException("Invalid readiness gate.");
        }

        if (gates.count(gate.id)) {
            throw LaunchException("Duplicate readiness gate.");
        }

        gates.emplace(gate.id, gate);
    }

    void evaluateGate(
        const string& id,
        bool passed,
        const string& evidence,
        const string& evaluatorId
    ) {
        auto iterator = gates.find(id);

        if (iterator == gates.end()) {
            throw LaunchException("Unknown readiness gate.");
        }

        if (stakeholders.count(evaluatorId) == 0) {
            throw LaunchException("Evaluator is not registered.");
        }

        if (!validText(evidence)) {
            throw LaunchException("Gate evidence is required.");
        }

        ReadinessGate& gate = iterator->second;

        gate.status = passed ? ReviewStatus::Passed : ReviewStatus::Failed;
        gate.evidence = evidence;
        gate.evaluator = evaluatorId;

        record(
            "GATE_EVALUATED: " + gate.name +
            " = " + (passed ? "PASSED" : "FAILED")
        );
    }

    ReadinessResult evaluateReadiness() const {
        ReadinessResult result;

        for (const auto& entry : tasks) {
            if (policy.requireAllTasksCompleted &&
                entry.second.state != TaskState::Completed) {
                result.incompleteTasks.push_back(entry.first);
            }
        }

        for (const auto& entry : risks) {
            const Risk& risk = entry.second;

            if (!risk.resolved && policy.blockHighRisks &&
                (risk.severity() == RiskSeverity::High ||
                 risk.severity() == RiskSeverity::Critical)) {
                result.unresolvedHighRisks.push_back(risk.id);
            }
        }

        for (const auto& entry : gates) {
            const ReadinessGate& gate = entry.second;

            if (policy.requireMandatoryGates && gate.mandatory &&
                gate.status != ReviewStatus::Passed) {
                result.failedGates.push_back(gate.id);
            }
        }

        result.ready =
            result.incompleteTasks.empty() &&
            result.unresolvedHighRisks.empty() &&
            result.failedGates.empty();

        return result;
    }

    void approveLaunch(const string& approverId) {
        requireState({
            LaunchState::Planning,
            LaunchState::InProgress,
            LaunchState::Ready
        });

        auto iterator = stakeholders.find(approverId);

        if (iterator == stakeholders.end() ||
            (policy.requireAuthorizedApproval &&
             !iterator->second.authorized)) {
            throw LaunchException("Authorized approver required.");
        }

        ReadinessResult readiness = evaluateReadiness();

        if (!readiness.ready) {
            throw LaunchException("Launch readiness requirements failed.");
        }

        state = LaunchState::Approved;
        record("LAUNCH_APPROVED: " + iterator->second.name);
    }

    void launch() {
        requireState({LaunchState::Approved});

        if (policy.requireReleaseDate && !releaseDateReached()) {
            throw LaunchException("Release date has not arrived.");
        }

        state = LaunchState::Launched;
        record("PRODUCT_LAUNCHED: " + productName);
    }

    void pause(const string& reason) {
        requireState({
            LaunchState::InProgress,
            LaunchState::Ready,
            LaunchState::Approved,
            LaunchState::Launched
        });

        if (!validText(reason)) {
            throw LaunchException("Pause reason is required.");
        }

        state = LaunchState::Paused;
        record("LAUNCH_PAUSED: " + reason);
    }

    void rollback(const string& reason) {
        requireState({LaunchState::Launched});

        if (!validText(reason)) {
            throw LaunchException("Rollback reason is required.");
        }

        state = LaunchState::RolledBack;
        record("ROLLBACK: " + reason);
    }

    void printReport() const {
        int completed = 0;

        for (const auto& entry : tasks) {
            if (entry.second.state == TaskState::Completed) {
                ++completed;
            }
        }

        double percentage = tasks.empty()
            ? 0.0
            : static_cast<double>(completed) / tasks.size() * 100.0;

        cout << "\n========== PRODUCT LAUNCH REPORT ==========\n";
        cout << "Product: " << productName << '\n';
        cout << "Market: " << market << '\n';
        cout << "Strategy: " << strategy << '\n';
        cout << "State: " << toString(state) << '\n';
        cout << "Tasks completed: " << completed
             << "/" << tasks.size() << '\n';
        cout << fixed << setprecision(2);
        cout << "Completion: " << percentage << "%\n";

        cout << "\nTASK STATUS\n";

        for (const auto& entry : tasks) {
            cout << entry.first << " | "
                 << entry.second.name << " | "
                 << toString(entry.second.state) << '\n';
        }

        cout << "\nRISK REGISTER\n";

        for (const auto& entry : risks) {
            const Risk& risk = entry.second;

            cout << risk.id << " | Score: " << risk.score()
                 << " | Severity: " << toString(risk.severity())
                 << " | Resolved: "
                 << (risk.resolved ? "YES" : "NO") << '\n';
        }

        cout << "\nREADINESS GATES\n";

        for (const auto& entry : gates) {
            cout << entry.second.name << " | "
                 << (entry.second.status == ReviewStatus::Passed
                     ? "PASSED"
                     : entry.second.status == ReviewStatus::Failed
                         ? "FAILED" : "PENDING")
                 << '\n';
        }

        cout << "===========================================\n";
    }

    LaunchState getState() const {
        return state;
    }
};

int main() {
    try {
        LaunchPolicy policy;

        ProductLaunchEngine launch(
            "MarketPrism Analytics",
            "India",
            "",
            "Controlled B2B release with staged onboarding",
            policy
        );

        launch.addStakeholder({
            "P1", "Product Director", "Product",
            "director@example.com", true
        });

        launch.addStakeholder({
            "E1", "Engineering Lead", "Engineering",
            "engineering@example.com", false
        });

        launch.addStakeholder({
            "S1", "Security Lead", "Security",
            "security@example.com", false
        });

        launch.addStakeholder({
            "M1", "Marketing Lead", "Marketing",
            "marketing@example.com", false
        });

        launch.addTask({
            "T1", "Product scope approval", "P1",
            "Product", {}, 1
        });

        launch.addTask({
            "T2", "Production deployment", "E1",
            "Engineering", {"T1"}, 1
        });

        launch.addTask({
            "T3", "Security assessment", "S1",
            "Security", {"T2"}, 1
        });

        launch.addTask({
            "T4", "Marketing campaign preparation", "M1",
            "Marketing", {"T1"}, 2
        });

        launch.addTask({
            "T5", "Customer support readiness", "P1",
            "Operations", {"T3", "T4"}, 1
        });

        launch.addRisk({
            "R1", "Unexpected production traffic",
            "E1", "Load testing and autoscaling",
            3, 4, false
        });

        launch.addRisk({
            "R2", "Unauthorized customer data access",
            "S1", "Encryption and access reviews",
            2, 5, false
        });

        launch.addGate({
            "G1", "Technical readiness", true
        });

        launch.addGate({
            "G2", "Security readiness", true
        });

        launch.addGate({
            "G3", "Marketing readiness", true
        });

        cout << "\nDEPENDENCY EXECUTION ORDER\n";

        vector<string> order = launch.executionOrder();

        for (const string& id : order) {
            cout << id << " ";
        }

        cout << "\n\nEXECUTING TASKS\n";

        for (const string& id : order) {
            launch.startTask(id);
            launch.completeTask(id);
        }

        launch.resolveRisk("R1", "Load testing completed.");
        launch.resolveRisk("R2", "Security assessment passed.");

        launch.evaluateGate(
            "G1", true, "Deployment tests passed.", "E1"
        );

        launch.evaluateGate(
            "G2", true, "Security assessment approved.", "S1"
        );

        launch.evaluateGate(
            "G3", true, "Campaign assets approved.", "M1"
        );

        ReadinessResult readiness = launch.evaluateReadiness();

        cout << "\nREADINESS: "
             << (readiness.ready ? "READY" : "NOT READY") << '\n';

        if (!readiness.ready) {
            for (const string& id : readiness.incompleteTasks) {
                cout << "Incomplete task: " << id << '\n';
            }

            for (const string& id : readiness.unresolvedHighRisks) {
                cout << "Unresolved risk: " << id << '\n';
            }

            for (const string& id : readiness.failedGates) {
                cout << "Failed gate: " << id << '\n';
            }

            throw LaunchException("Launch cannot proceed.");
        }

        launch.approveLaunch("P1");
        launch.launch();
        launch.printReport();

        cout << "\nFINAL STATE: "
             << toString(launch.getState()) << '\n';

        // Invalid state transition must fail safely.
        try {
            launch.approveLaunch("P1");
        } catch (const LaunchException& error) {
            cout << "\nEXPECTED POLICY ERROR: "
                 << error.what() << '\n';
        }

        // Circular dependency validation.
        try {
            launch.addTask({
                "T6", "Invalid task", "P1",
                "Product", {"T6"}, 1
            });
        } catch (const LaunchException& error) {
            cout << "EXPECTED DEPENDENCY ERROR: "
                 << error.what() << '\n';
        }

    } catch (const exception& error) {
        cerr << "LAUNCH ENGINE ERROR: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
