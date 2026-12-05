#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

enum class Channel {
    Organic,
    Paid,
    Referral,
    Content,
    Partnership
};

enum class Lifecycle {
    Acquired,
    Activated,
    Retained,
    Paying,
    Churned
};

string channelName(Channel channel) {
    switch (channel) {
        case Channel::Organic: return "Organic";
        case Channel::Paid: return "Paid";
        case Channel::Referral: return "Referral";
        case Channel::Content: return "Content";
        case Channel::Partnership: return "Partnership";
    }
    throw invalid_argument("Unknown acquisition channel.");
}

struct User {
    string id;
    Channel channel;
    Lifecycle lifecycle = Lifecycle::Acquired;
    set<int> retainedDays;
    set<string> referrals;
    double revenue = 0.0;
    bool activated = false;
};

struct GrowthMetrics {
    size_t acquired = 0;
    size_t activated = 0;
    size_t retained = 0;
    size_t paying = 0;
    double revenue = 0.0;
    double referrals = 0.0;

    double activationRate() const {
        return acquired ? static_cast<double>(activated) / acquired : 0.0;
    }

    double retentionRate() const {
        return acquired ? static_cast<double>(retained) / acquired : 0.0;
    }

    double paymentConversion() const {
        return acquired ? static_cast<double>(paying) / acquired : 0.0;
    }

    double arpu() const {
        return acquired ? revenue / acquired : 0.0;
    }

    double arppu() const {
        return paying ? revenue / paying : 0.0;
    }

    double referralCoefficient() const {
        return acquired ? referrals / acquired : 0.0;
    }
};

class GrowthGovernanceEngine {
private:
    map<string, User> users;
    map<Channel, double> channelSpend;

    const User& getUser(const string& id) const {
        auto it = users.find(id);

        if (it == users.end()) {
            throw invalid_argument("Unknown user: " + id);
        }

        return it->second;
    }

    User& getUser(const string& id) {
        auto it = users.find(id);

        if (it == users.end()) {
            throw invalid_argument("Unknown user: " + id);
        }

        return it->second;
    }

public:
    void acquire(const string& id, Channel channel) {
        if (id.empty()) {
            throw invalid_argument("User ID cannot be empty.");
        }

        if (users.count(id)) {
            throw invalid_argument("Duplicate user ID.");
        }

        users.emplace(id, User{id, channel});
    }

    void activate(const string& id) {
        User& user = getUser(id);

        if (user.lifecycle == Lifecycle::Churned) {
            throw logic_error("Churned user cannot be activated.");
        }

        user.activated = true;
        user.lifecycle = Lifecycle::Activated;
    }

    void retain(const string& id, int day) {
        User& user = getUser(id);

        if (!user.activated) {
            throw logic_error("User must be activated first.");
        }

        if (day < 0) {
            throw invalid_argument("Retention day cannot be negative.");
        }

        user.retainedDays.insert(day);
        user.lifecycle = Lifecycle::Retained;
    }

    void purchase(const string& id, double amount) {
        User& user = getUser(id);

        if (!isfinite(amount) || amount <= 0) {
            throw invalid_argument("Purchase must be positive and finite.");
        }

        if (user.lifecycle == Lifecycle::Churned) {
            throw logic_error("Churned users cannot purchase.");
        }

        user.revenue += amount;
        user.lifecycle = Lifecycle::Paying;
    }

    void refer(const string& referrerId, const string& newId) {
        User& referrer = getUser(referrerId);

        if (referrerId == newId) {
            throw invalid_argument("Self-referrals are not allowed.");
        }

        acquire(newId, Channel::Referral);
        referrer.referrals.insert(newId);
    }

    void churn(const string& id) {
        getUser(id).lifecycle = Lifecycle::Churned;
    }

    void recordSpend(Channel channel, double amount) {
        if (!isfinite(amount) || amount < 0) {
            throw invalid_argument("Invalid marketing expenditure.");
        }

        channelSpend[channel] += amount;
    }

    GrowthMetrics calculateMetrics(int retentionDay) const {
        if (retentionDay < 0) {
            throw invalid_argument("Retention day cannot be negative.");
        }

        GrowthMetrics metrics;
        metrics.acquired = users.size();

        for (const auto& [id, user] : users) {
            metrics.activated += user.activated ? 1 : 0;
            metrics.retained += user.retainedDays.count(retentionDay) ? 1 : 0;
            metrics.paying += user.revenue > 0 ? 1 : 0;
            metrics.revenue += user.revenue;
            metrics.referrals += user.referrals.size();
        }

        return metrics;
    }

    double calculateCAC(Channel channel) const {
        size_t acquired = count_if(
            users.begin(),
            users.end(),
            [channel](const auto& entry) {
                return entry.second.channel == channel;
            }
        );

        if (!acquired) return 0.0;

        auto it = channelSpend.find(channel);
        double spend = it == channelSpend.end() ? 0.0 : it->second;

        return spend / acquired;
    }

    double calculateLTV(
        double monthlyRevenue,
        double monthlyChurn,
        double grossMargin
    ) const {
        if (!isfinite(monthlyRevenue) || monthlyRevenue < 0) {
            throw invalid_argument("Invalid monthly revenue.");
        }

        if (
            !isfinite(monthlyChurn) ||
            monthlyChurn <= 0 ||
            monthlyChurn > 1
        ) {
            throw invalid_argument("Churn must be in (0, 1].");
        }

        if (
            !isfinite(grossMargin) ||
            grossMargin < 0 ||
            grossMargin > 1
        ) {
            throw invalid_argument("Invalid gross margin.");
        }

        return monthlyRevenue * grossMargin / monthlyChurn;
    }

    bool canScaleAcquisition(
        double monthlyRevenue,
        double monthlyChurn,
        double grossMargin,
        double cac,
        double minimumRatio = 3.0
    ) const {
        if (!isfinite(cac) || cac <= 0 || minimumRatio <= 0) {
            throw invalid_argument("Invalid scaling parameters.");
        }

        const double ltv = calculateLTV(
            monthlyRevenue, monthlyChurn, grossMargin
        );

        return ltv / cac >= minimumRatio;
    }

    void printChannelReport() const {
        cout << "\nCHANNEL CAC\n";

        for (const auto& [channel, spend] : channelSpend) {
            cout << channelName(channel)
                 << ": " << fixed << setprecision(2)
                 << calculateCAC(channel) << '\n';
        }
    }
};

struct Experiment {
    string name;
    int controlVisitors;
    int controlConversions;
    int variantVisitors;
    int variantConversions;

    void validate() const {
        if (
            controlVisitors <= 0 ||
            variantVisitors <= 0 ||
            controlConversions < 0 ||
            variantConversions < 0 ||
            controlConversions > controlVisitors ||
            variantConversions > variantVisitors
        ) {
            throw invalid_argument("Invalid experiment data.");
        }
    }

    void evaluate() const {
        validate();

        double control =
            static_cast<double>(controlConversions) / controlVisitors;

        double variant =
            static_cast<double>(variantConversions) / variantVisitors;

        cout << "\nEXPERIMENT: " << name << '\n';
        cout << "Control conversion: " << control * 100 << "%\n";
        cout << "Variant conversion: " << variant * 100 << "%\n";
        cout << "Absolute lift: " << (variant - control) * 100 << " pp\n";

        if (control > 0) {
            cout << "Relative lift: "
                 << (variant / control - 1) * 100 << "%\n";
        }

        cout << "Statistical significance: Not established by this calculation.\n";
    }
};

int main() {
    try {
        GrowthGovernanceEngine engine;

        const vector<Channel> channels = {
            Channel::Organic,
            Channel::Paid,
            Channel::Referral,
            Channel::Content,
            Channel::Partnership
        };

        // Acquisition and lifecycle simulation.
        for (int i = 1; i <= 100; ++i) {
            string id = "USER-" + to_string(i);
            Channel channel = channels[(i - 1) % channels.size()];

            engine.acquire(id, channel);

            if (i % 5 != 0) {
                engine.activate(id);
                engine.retain(id, 7);
            }

            if (i % 4 == 0) {
                engine.purchase(id, 499.0);
            }

            if (i % 10 == 0) {
                engine.refer(id, "REF-" + to_string(i));
            }
        }

        engine.recordSpend(Channel::Paid, 12000);
        engine.recordSpend(Channel::Organic, 500);
        engine.recordSpend(Channel::Content, 3000);
        engine.recordSpend(Channel::Referral, 1000);
        engine.recordSpend(Channel::Partnership, 5000);

        GrowthMetrics metrics = engine.calculateMetrics(7);

        cout << fixed << setprecision(4);
        cout << "GROWTH PRODUCT GOVERNANCE ENGINE\n\n";

        cout << "Acquired users: " << metrics.acquired << '\n';
        cout << "Activated users: " << metrics.activated << '\n';
        cout << "Activation rate: " << metrics.activationRate() * 100 << "%\n";
        cout << "Day-7 retention: " << metrics.retentionRate() * 100 << "%\n";
        cout << "Paying users: " << metrics.paying << '\n';
        cout << "Payment conversion: "
             << metrics.paymentConversion() * 100 << "%\n";
        cout << "Revenue: " << metrics.revenue << '\n';
        cout << "ARPU: " << metrics.arpu() << '\n';
        cout << "ARPPU: " << metrics.arppu() << '\n';
        cout << "Referral coefficient: "
             << metrics.referralCoefficient() << '\n';

        engine.printChannelReport();

        double ltv = engine.calculateLTV(499, 0.05, 0.80);
        double cac = engine.calculateCAC(Channel::Paid);

        cout << "\nUNIT ECONOMICS\n";
        cout << "LTV: " << ltv << '\n';
        cout << "Paid CAC: " << cac << '\n';
        cout << "LTV/CAC: " << ltv / cac << '\n';

        cout << "Acquisition scaling eligible: "
             << (engine.canScaleAcquisition(499, 0.05, 0.80, cac)
                 ? "YES" : "NO") << '\n';

        Experiment experiment{
            "Onboarding Optimization",
            500, 320,
            500, 370
        };

        experiment.evaluate();

        cout << "\nVALIDATION\n";
        cout << "Repository-independent growth calculations completed.\n";

        return 0;

    } catch (const exception& error) {
        cerr << "Execution error: " << error.what() << '\n';
        return 1;
    }
}
