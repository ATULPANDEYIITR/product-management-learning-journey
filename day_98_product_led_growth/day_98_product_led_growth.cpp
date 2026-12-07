#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

enum class Plan {
    Free,
    Trial,
    Pro,
    Business
};

enum class SubscriptionStatus {
    None,
    Trialing,
    Active,
    Expired,
    Cancelled
};

enum class GrowthStage {
    SignedUp,
    Onboarding,
    Activated,
    Paying,
    Expanded,
    Churned
};

string toString(Plan plan) {
    switch (plan) {
        case Plan::Free: return "Free";
        case Plan::Trial: return "Trial";
        case Plan::Pro: return "Pro";
        case Plan::Business: return "Business";
    }

    throw runtime_error("Unknown plan.");
}

struct Pricing {
    static double monthlyPrice(Plan plan) {
        switch (plan) {
            case Plan::Free: return 0.0;
            case Plan::Trial: return 0.0;
            case Plan::Pro: return 49.0;
            case Plan::Business: return 199.0;
        }

        throw runtime_error("Invalid pricing configuration.");
    }

    static size_t featureLimit(Plan plan) {
        switch (plan) {
            case Plan::Free: return 3;
            case Plan::Trial: return 20;
            case Plan::Pro: return 100;
            case Plan::Business: return 1000;
        }

        throw runtime_error("Invalid feature limit.");
    }
};

struct GrowthEvent {
    string eventId;
    string userId;
    string eventType;
    string description;
};

struct User {
    string id;
    string email;
    Plan plan = Plan::Free;
    SubscriptionStatus status = SubscriptionStatus::None;
    GrowthStage stage = GrowthStage::SignedUp;

    set<string> activatedFeatures;

    size_t monthlyUsage = 0;
    size_t invitations = 0;

    bool activated = false;
    bool referred = false;
};

struct GrowthMetrics {
    size_t signups = 0;
    size_t activated = 0;
    size_t paying = 0;
    size_t expanded = 0;
    size_t cancelled = 0;

    double revenue = 0.0;

    double activationRate() const {
        return signups == 0
            ? 0.0
            : 100.0 * activated / signups;
    }

    double conversionRate() const {
        return signups == 0
            ? 0.0
            : 100.0 * paying / signups;
    }
};

class GrowthEngine {
private:
    map<string, User> users;
    map<string, string> emailIndex;
    vector<GrowthEvent> events;

    double monthlyRevenue = 0.0;
    size_t nextEventId = 1;

    const set<string> coreFeatures = {
        "project_created",
        "report_generated",
        "collaborator_invited"
    };

    void record(
        const string& userId,
        const string& type,
        const string& description
    ) {
        events.push_back({
            "EVT-" + to_string(nextEventId++),
            userId,
            type,
            description
        });
    }

    User& getUser(const string& userId) {
        auto iterator = users.find(userId);

        if (iterator == users.end()) {
            throw invalid_argument("Unknown user.");
        }

        return iterator->second;
    }

    static void validateEmail(const string& email) {
        if (
            email.empty() ||
            email.size() > 254 ||
            email.find('@') == string::npos ||
            email.find('.') == string::npos
        ) {
            throw invalid_argument("Invalid email address.");
        }

        if (
            email.find(' ') != string::npos ||
            email.find('\n') != string::npos
        ) {
            throw invalid_argument("Whitespace is not allowed in email.");
        }
    }

    bool hasActivationMilestone(const User& user) const {
        return includes(
            user.activatedFeatures.begin(),
            user.activatedFeatures.end(),
            coreFeatures.begin(),
            coreFeatures.end()
        );
    }

public:
    string signup(
        const string& email,
        bool trial = false,
        bool referred = false
    ) {
        validateEmail(email);

        if (emailIndex.count(email)) {
            throw invalid_argument("Email already registered.");
        }

        string userId = "USR-" + to_string(users.size() + 1);

        User user;
        user.id = userId;
        user.email = email;
        user.plan = trial ? Plan::Trial : Plan::Free;
        user.status = trial
            ? SubscriptionStatus::Trialing
            : SubscriptionStatus::None;
        user.referred = referred;

        users.emplace(userId, user);
        emailIndex.emplace(email, userId);

        record(
            userId,
            "signup",
            trial ? "Free trial acquisition" : "Freemium acquisition"
        );

        return userId;
    }

    void completeOnboarding(const string& userId) {
        User& user = getUser(userId);

        if (
            user.stage != GrowthStage::SignedUp &&
            user.stage != GrowthStage::Onboarding
        ) {
            throw logic_error("Invalid onboarding transition.");
        }

        user.stage = GrowthStage::Onboarding;

        record(userId, "onboarding_completed", "Setup completed.");
    }

    bool useFeature(
        const string& userId,
        const string& feature
    ) {
        User& user = getUser(userId);

        if (!coreFeatures.count(feature)) {
            throw invalid_argument("Unsupported core feature.");
        }

        if (
            user.activatedFeatures.size() >=
                Pricing::featureLimit(user.plan) &&
            !user.activatedFeatures.count(feature)
        ) {
            throw runtime_error("Plan feature limit exceeded.");
        }

        user.activatedFeatures.insert(feature);
        ++user.monthlyUsage;

        record(userId, "feature_used", feature);

        if (!user.activated && hasActivationMilestone(user)) {
            user.activated = true;
            user.stage = GrowthStage::Activated;

            record(
                userId,
                "activation",
                "All core value milestones achieved."
            );
        }

        return user.activated;
    }

    void upgrade(const string& userId, Plan target) {
        User& user = getUser(userId);

        if (target != Plan::Pro && target != Plan::Business) {
            throw invalid_argument("Target must be a paid plan.");
        }

        if (!user.activated) {
            throw runtime_error("Activation required before conversion.");
        }

        if (user.status == SubscriptionStatus::Active) {
            throw runtime_error("Subscription is already active.");
        }

        Plan previous = user.plan;

        user.plan = target;
        user.status = SubscriptionStatus::Active;
        user.stage = GrowthStage::Paying;

        monthlyRevenue += Pricing::monthlyPrice(target);

        record(
            userId,
            "upgrade",
            toString(previous) + " -> " + toString(target)
        );
    }

    bool evaluateExpansion(const string& userId) {
        User& user = getUser(userId);

        if (
            user.plan != Plan::Pro ||
            user.status != SubscriptionStatus::Active ||
            user.monthlyUsage < 50
        ) {
            return false;
        }

        monthlyRevenue -= Pricing::monthlyPrice(Plan::Pro);
        monthlyRevenue += Pricing::monthlyPrice(Plan::Business);

        user.plan = Plan::Business;
        user.stage = GrowthStage::Expanded;

        record(
            userId,
            "expansion",
            "Pro -> Business based on sustained usage."
        );

        return true;
    }

    void cancel(const string& userId) {
        User& user = getUser(userId);

        if (user.status != SubscriptionStatus::Active) {
            throw runtime_error("No active subscription.");
        }

        monthlyRevenue -= Pricing::monthlyPrice(user.plan);
        monthlyRevenue = max(0.0, monthlyRevenue);

        user.plan = Plan::Free;
        user.status = SubscriptionStatus::Cancelled;
        user.stage = GrowthStage::Churned;

        record(userId, "cancellation", "Paid subscription cancelled.");
    }

    void expireTrial(const string& userId) {
        User& user = getUser(userId);

        if (user.status != SubscriptionStatus::Trialing) {
            throw runtime_error("User does not have an active trial.");
        }

        user.plan = Plan::Free;
        user.status = SubscriptionStatus::Expired;

        record(userId, "trial_expired", "Trial returned to free plan.");
    }

    GrowthMetrics calculateMetrics() const {
        GrowthMetrics metrics;

        metrics.signups = users.size();
        metrics.revenue = monthlyRevenue;

        for (const auto& entry : users) {
            const User& user = entry.second;

            if (user.activated) {
                ++metrics.activated;
            }

            if (user.status == SubscriptionStatus::Active) {
                ++metrics.paying;
            }

            if (user.stage == GrowthStage::Expanded) {
                ++metrics.expanded;
            }

            if (user.status == SubscriptionStatus::Cancelled) {
                ++metrics.cancelled;
            }
        }

        return metrics;
    }

    void printFunnel() const {
        map<string, size_t> counts;

        for (const auto& event : events) {
            ++counts[event.eventType];
        }

        cout << "\nEVENT FUNNEL\n";

        for (const auto& entry : counts) {
            cout << left << setw(24)
                 << entry.first << entry.second << '\n';
        }
    }

    void printMetrics() const {
        const GrowthMetrics metrics = calculateMetrics();

        cout << fixed << setprecision(2);

        cout << "\nPRODUCT-LED GROWTH METRICS\n";
        cout << "--------------------------\n";

        cout << "Signups: " << metrics.signups << '\n';
        cout << "Activated users: " << metrics.activated << '\n';
        cout << "Paying users: " << metrics.paying << '\n';
        cout << "Expanded accounts: " << metrics.expanded << '\n';
        cout << "Cancelled subscriptions: " << metrics.cancelled << '\n';

        cout << "Activation rate: "
             << metrics.activationRate() << "%\n";

        cout << "Conversion rate: "
             << metrics.conversionRate() << "%\n";

        cout << "Monthly recurring revenue: $"
             << metrics.revenue << '\n';

        printFunnel();
    }

    size_t userCount() const {
        return users.size();
    }

    size_t eventCount() const {
        return events.size();
    }
};

int main() {
    try {
        GrowthEngine engine;

        const string alice = engine.signup(
            "alice@example.com",
            true
        );

        const string bob = engine.signup(
            "bob@example.com",
            false,
            true
        );

        engine.completeOnboarding(alice);
        engine.completeOnboarding(bob);

        const vector<string> coreFeatures = {
            "project_created",
            "report_generated",
            "collaborator_invited"
        };

        for (const auto& feature : coreFeatures) {
            engine.useFeature(alice, feature);
            engine.useFeature(bob, feature);
        }

        engine.upgrade(alice, Plan::Pro);

        // Simulate usage accumulated over a billing period.
        for (int i = 0; i < 50; ++i) {
            engine.useFeature(alice, "project_created");
        }

        const bool expanded = engine.evaluateExpansion(alice);

        if (!expanded) {
            throw runtime_error("Expected account expansion failed.");
        }

        engine.printMetrics();

        if (engine.userCount() != 2) {
            throw runtime_error("Unexpected user count.");
        }

        if (engine.eventCount() < 10) {
            throw runtime_error("Unexpected event count.");
        }

        cout << "\nAll governance and growth assertions passed.\n";

    } catch (const exception& error) {
        cerr << "Execution error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
