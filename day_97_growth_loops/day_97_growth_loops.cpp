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

enum class LoopType {
    Viral,
    Content,
    Paid,
    Referral,
    ProductLed
};

enum class ReviewState {
    Active,
    Paused,
    Rejected
};

enum class CheckState {
    Pending,
    Passed,
    Failed
};

enum class MergeDecision {
    Eligible,
    Ineligible
};

string toString(LoopType type) {
    switch (type) {
        case LoopType::Viral: return "Viral";
        case LoopType::Content: return "Content";
        case LoopType::Paid: return "Paid";
        case LoopType::Referral: return "Referral";
        case LoopType::ProductLed: return "Product-led";
    }
    throw logic_error("Unknown loop type");
}

struct GrowthMetrics {
    double conversionRate;
    double outputsPerConversion;
    double retentionRate;
    double acquisitionCost;
    double revenuePerConversion;

    void validate() const {
        if (
            !isfinite(conversionRate) ||
            conversionRate < 0 || conversionRate > 1
        ) {
            throw invalid_argument("Invalid conversion rate");
        }

        if (
            !isfinite(retentionRate) ||
            retentionRate < 0 || retentionRate > 1
        ) {
            throw invalid_argument("Invalid retention rate");
        }

        if (
            !isfinite(outputsPerConversion) ||
            !isfinite(acquisitionCost) ||
            !isfinite(revenuePerConversion) ||
            outputsPerConversion < 0 ||
            acquisitionCost < 0 ||
            revenuePerConversion < 0
        ) {
            throw invalid_argument("Invalid economic metric");
        }
    }

    double coefficient() const {
        return conversionRate * outputsPerConversion;
    }

    double effectiveGrowth() const {
        return coefficient() * retentionRate;
    }

    double marginPerVisitor() const {
        return conversionRate * revenuePerConversion
            - acquisitionCost;
    }
};

struct GrowthLoop {
    string id;
    LoopType type;
    GrowthMetrics metrics;
    ReviewState state = ReviewState::Active;
};

struct StatusCheck {
    string name;
    CheckState state;
};

struct GrowthPolicy {
    double minimumRetention = 0.30;
    double maximumAcquisitionCost = 50.0;
    bool requirePositiveMargin = true;
    bool requireApprovedLoop = true;
};

struct EligibilityResult {
    MergeDecision decision;
    vector<string> reasons;
};

class GrowthGovernanceEngine {
private:
    map<string, GrowthLoop> loops;
    map<string, vector<StatusCheck>> checks;
    map<string, set<string>> completedConversations;
    GrowthPolicy policy;

public:
    explicit GrowthGovernanceEngine(GrowthPolicy configuration)
        : policy(configuration) {
        if (
            policy.minimumRetention < 0 ||
            policy.minimumRetention > 1 ||
            policy.maximumAcquisitionCost < 0
        ) {
            throw invalid_argument("Invalid governance policy");
        }
    }

    void registerLoop(const GrowthLoop& loop) {
        if (loop.id.empty() || loop.id.size() > 100) {
            throw invalid_argument("Invalid loop identifier");
        }

        loop.metrics.validate();

        if (loops.count(loop.id)) {
            throw invalid_argument("Duplicate loop identifier");
        }

        loops.emplace(loop.id, loop);
    }

    void setState(const string& id, ReviewState state) {
        auto it = loops.find(id);

        if (it == loops.end()) {
            throw invalid_argument("Unknown growth loop");
        }

        it->second.state = state;
    }

    void recordCheck(
        const string& loopId,
        const string& name,
        CheckState state
    ) {
        if (!loops.count(loopId)) {
            throw invalid_argument("Unknown growth loop");
        }

        if (name.empty() || name.size() > 100) {
            throw invalid_argument("Invalid check name");
        }

        auto& entries = checks[loopId];

        auto existing = find_if(
            entries.begin(),
            entries.end(),
            [&](const StatusCheck& check) {
                return check.name == name;
            }
        );

        if (existing == entries.end()) {
            entries.push_back({name, state});
        } else {
            existing->state = state;
        }
    }

    void resolveConversation(
        const string& loopId,
        const string& conversationId
    ) {
        if (!loops.count(loopId) || conversationId.empty()) {
            throw invalid_argument("Invalid conversation");
        }

        completedConversations[loopId].insert(conversationId);
    }

    EligibilityResult evaluate(const string& id) const {
        auto it = loops.find(id);

        if (it == loops.end()) {
            throw invalid_argument("Unknown growth loop");
        }

        const GrowthLoop& loop = it->second;
        vector<string> reasons;

        if (policy.requireApprovedLoop &&
            loop.state != ReviewState::Active) {
            reasons.push_back("Growth loop is not active");
        }

        if (
            loop.metrics.retentionRate < policy.minimumRetention
        ) {
            reasons.push_back("Retention below minimum threshold");
        }

        if (
            loop.metrics.acquisitionCost >
            policy.maximumAcquisitionCost
        ) {
            reasons.push_back("Acquisition cost exceeds limit");
        }

        if (
            policy.requirePositiveMargin &&
            loop.metrics.marginPerVisitor() < 0
        ) {
            reasons.push_back("Negative contribution margin");
        }

        auto checkIt = checks.find(id);

        if (checkIt == checks.end() || checkIt->second.empty()) {
            reasons.push_back("No automated checks recorded");
        } else {
            for (const auto& check : checkIt->second) {
                if (check.state != CheckState::Passed) {
                    reasons.push_back(
                        "Check not passed: " + check.name
                    );
                }
            }
        }

        auto conversationIt = completedConversations.find(id);

        if (
            conversationIt == completedConversations.end() ||
            conversationIt->second.empty()
        ) {
            reasons.push_back("Unresolved growth discussions");
        }

        return {
            reasons.empty()
                ? MergeDecision::Eligible
                : MergeDecision::Ineligible,
            reasons
        };
    }

    void printReport() const {
        cout << fixed << setprecision(4);

        for (const auto& [id, loop] : loops) {
            auto result = evaluate(id);

            cout << "\nGrowth loop: " << id << '\n';
            cout << "Type: " << toString(loop.type) << '\n';
            cout << "Growth coefficient: "
                 << loop.metrics.coefficient() << '\n';
            cout << "Retention-adjusted coefficient: "
                 << loop.metrics.effectiveGrowth() << '\n';
            cout << "Margin per visitor: "
                 << loop.metrics.marginPerVisitor() << '\n';

            cout << "Decision: "
                 << (
                     result.decision == MergeDecision::Eligible
                     ? "ELIGIBLE"
                     : "INELIGIBLE"
                 ) << '\n';

            for (const auto& reason : result.reasons) {
                cout << "  - " << reason << '\n';
            }
        }
    }

    double simulate(
        const string& id,
        double initialUsers,
        int periods,
        double marketLimit
    ) const {
        if (
            initialUsers < 0 ||
            periods < 0 ||
            marketLimit <= 0 ||
            !isfinite(initialUsers) ||
            !isfinite(marketLimit)
        ) {
            throw invalid_argument("Invalid simulation parameters");
        }

        auto it = loops.find(id);

        if (it == loops.end()) {
            throw invalid_argument("Unknown growth loop");
        }

        double users = min(initialUsers, marketLimit);
        const double multiplier =
            1.0 + it->second.metrics.effectiveGrowth();

        for (int period = 0; period < periods; ++period) {
            users = min(marketLimit, users * multiplier);
        }

        return users;
    }
};

int main() {
    try {
        GrowthPolicy policy;
        policy.minimumRetention = 0.30;
        policy.maximumAcquisitionCost = 50.0;
        policy.requirePositiveMargin = true;

        GrowthGovernanceEngine engine(policy);

        engine.registerLoop({
            "viral-sharing",
            LoopType::Viral,
            {0.12, 1.8, 0.70, 0.0, 0.0}
        });

        engine.registerLoop({
            "content-distribution",
            LoopType::Content,
            {0.08, 1.4, 0.75, 0.10, 25.0}
        });

        engine.registerLoop({
            "paid-acquisition",
            LoopType::Paid,
            {0.10, 1.0, 0.80, 2.50, 40.0}
        });

        engine.registerLoop({
            "customer-referrals",
            LoopType::Referral,
            {0.25, 1.5, 0.85, 0.50, 30.0}
        });

        engine.registerLoop({
            "product-invitations",
            LoopType::ProductLed,
            {0.15, 2.0, 0.80, 0.20, 35.0}
        });

        for (const string id : {
            "viral-sharing",
            "content-distribution",
            "paid-acquisition",
            "customer-referrals",
            "product-invitations"
        }) {
            engine.recordCheck(
                id, "data-integrity", CheckState::Passed
            );

            engine.recordCheck(
                id, "conversion-validation", CheckState::Passed
            );

            engine.resolveConversation(id, "growth-review-001");
        }

        engine.recordCheck(
            "paid-acquisition",
            "budget-control",
            CheckState::Failed
        );

        engine.setState(
            "content-distribution",
            ReviewState::Paused
        );

        engine.printReport();

        cout << "\nSIX-PERIOD FORECAST\n";

        cout << "Referral users from 10000 initial users: "
             << engine.simulate(
                    "customer-referrals",
                    10000,
                    6,
                    1000000
                )
             << '\n';

        // Validation: a negative initial cohort must be rejected.
        bool rejected = false;

        try {
            engine.simulate("viral-sharing", -10, 3, 100000);
        } catch (const invalid_argument&) {
            rejected = true;
        }

        if (!rejected) {
            throw logic_error("Negative cohort validation failed");
        }

        cout << "\nValidation tests passed.\n";
    } catch (const exception& error) {
        cerr << "Governance engine error: "
             << error.what() << '\n';
        return 1;
    }

    return 0;
}
