#include <algorithm>
#include <cmath>
#include <ctime>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

using namespace std;

class ValidationError : public runtime_error {
public:
    explicit ValidationError(const string& message)
        : runtime_error(message) {}
};

enum class AcquisitionChannel {
    Organic,
    Referral,
    WordOfMouth,
    Paid,
    Sales
};

enum class SurveyAnswer {
    VeryDisappointed,
    SomewhatDisappointed,
    NotDisappointed,
    NotApplicable
};

enum class SignalType {
    Retention,
    Referral,
    WillingnessToPay,
    WorkflowDependency,
    CustomerUrgency,
    CompetitorReplacement
};

enum class CheckStatus {
    Pass,
    Fail,
    InsufficientEvidence
};

struct Customer {
    string id;
    string signupMonth;
    AcquisitionChannel channel;
    bool active;
    double monthlyRevenue;
    int referrals;
};

struct Usage {
    string customerId;
    string month;
    string action;
};

struct Survey {
    string respondentId;
    SurveyAnswer answer;
};

struct QualitativeSignal {
    string customerId;
    SignalType type;
    int strength;
    string evidence;
};

struct MetricResult {
    double value = 0.0;
    size_t sampleSize = 0;
    CheckStatus status = CheckStatus::InsufficientEvidence;
};

struct PMFReport {
    MetricResult ellis;
    MetricResult retention;
    MetricResult organic;
    MetricResult qualitative;
    double monthlyRevenue = 0.0;
    int activeCustomers = 0;
    string classification;
};

class PMFEngine {
private:
    unordered_map<string, Customer> customers;
    vector<Usage> usage;
    vector<Survey> surveys;
    vector<QualitativeSignal> signals;

    static bool validMonth(const string& month) {
        if (month.size() != 7 || month[4] != '-') {
            return false;
        }

        try {
            int year = stoi(month.substr(0, 4));
            int value = stoi(month.substr(5, 2));

            return year >= 2000 && value >= 1 && value <= 12;
        } catch (...) {
            return false;
        }
    }

    static bool organicChannel(AcquisitionChannel channel) {
        return channel == AcquisitionChannel::Organic ||
               channel == AcquisitionChannel::Referral ||
               channel == AcquisitionChannel::WordOfMouth;
    }

    static bool validAnswer(SurveyAnswer answer) {
        return answer == SurveyAnswer::VeryDisappointed ||
               answer == SurveyAnswer::SomewhatDisappointed ||
               answer == SurveyAnswer::NotDisappointed ||
               answer == SurveyAnswer::NotApplicable;
    }

    void validateCustomer(const Customer& c) const {
        if (c.id.empty()) {
            throw ValidationError("Customer ID cannot be empty.");
        }

        if (!validMonth(c.signupMonth)) {
            throw ValidationError("Invalid signup month.");
        }

        if (!isfinite(c.monthlyRevenue) || c.monthlyRevenue < 0) {
            throw ValidationError("Invalid customer revenue.");
        }

        if (c.referrals < 0) {
            throw ValidationError("Referral count cannot be negative.");
        }
    }

public:
    void addCustomer(const Customer& customer) {
        validateCustomer(customer);

        if (customers.count(customer.id)) {
            throw ValidationError("Duplicate customer ID.");
        }

        customers.emplace(customer.id, customer);
    }

    void addUsage(const Usage& event) {
        if (!customers.count(event.customerId)) {
            throw ValidationError("Usage references unknown customer.");
        }

        if (!validMonth(event.month) || event.action.empty()) {
            throw ValidationError("Invalid usage event.");
        }

        usage.push_back(event);
    }

    void addSurvey(const Survey& survey) {
        if (survey.respondentId.empty() || !validAnswer(survey.answer)) {
            throw ValidationError("Invalid survey response.");
        }

        auto duplicate = find_if(
            surveys.begin(), surveys.end(),
            [&](const Survey& item) {
                return item.respondentId == survey.respondentId;
            }
        );

        if (duplicate != surveys.end()) {
            throw ValidationError("Duplicate survey respondent.");
        }

        surveys.push_back(survey);
    }

    void addSignal(const QualitativeSignal& signal) {
        if (!customers.count(signal.customerId)) {
            throw ValidationError("Signal references unknown customer.");
        }

        if (signal.strength < 1 || signal.strength > 5 ||
            signal.evidence.empty()) {
            throw ValidationError("Invalid qualitative evidence.");
        }

        signals.push_back(signal);
    }

    MetricResult seanEllis(double threshold = 40.0) const {
        if (threshold < 0 || threshold > 100) {
            throw ValidationError("Invalid Ellis threshold.");
        }

        MetricResult result;
        result.sampleSize = surveys.size();

        if (surveys.empty()) return result;

        size_t positive = count_if(
            surveys.begin(), surveys.end(),
            [](const Survey& s) {
                return s.answer == SurveyAnswer::VeryDisappointed;
            }
        );

        result.value = 100.0 * positive / surveys.size();

        result.status = result.value >= threshold
            ? CheckStatus::Pass
            : CheckStatus::Fail;

        return result;
    }

    MetricResult retention(
        const string& cohortMonth,
        const string& activityMonth
    ) const {
        if (!validMonth(cohortMonth) || !validMonth(activityMonth)) {
            throw ValidationError("Invalid retention month.");
        }

        if (activityMonth < cohortMonth) {
            throw ValidationError("Activity precedes cohort.");
        }

        set<string> cohort;
        set<string> retained;

        for (const auto& [id, customer] : customers) {
            if (customer.signupMonth == cohortMonth) {
                cohort.insert(id);
            }
        }

        if (cohort.empty()) return {};

        for (const auto& event : usage) {
            if (event.month == activityMonth &&
                cohort.count(event.customerId)) {
                retained.insert(event.customerId);
            }
        }

        MetricResult result;
        result.sampleSize = cohort.size();
        result.value = 100.0 * retained.size() / cohort.size();
        result.status = CheckStatus::Pass;

        return result;
    }

    MetricResult organicAcquisition() const {
        MetricResult result;
        result.sampleSize = customers.size();

        if (customers.empty()) return result;

        size_t organic = count_if(
            customers.begin(), customers.end(),
            [](const auto& entry) {
                return organicChannel(entry.second.channel);
            }
        );

        result.value = 100.0 * organic / customers.size();
        result.status = result.value >= 20
            ? CheckStatus::Pass
            : CheckStatus::Fail;

        return result;
    }

    MetricResult qualitativeStrength() const {
        MetricResult result;
        result.sampleSize = signals.size();

        if (signals.empty()) return result;

        double total = accumulate(
            signals.begin(), signals.end(), 0.0,
            [](double sum, const QualitativeSignal& s) {
                return sum + s.strength;
            }
        );

        result.value = total / signals.size() * 20.0;
        result.status = result.value >= 60
            ? CheckStatus::Pass
            : CheckStatus::Fail;

        return result;
    }

    map<string, map<int, double>> cohortRetention() const {
        map<string, set<string>> cohorts;
        map<string, set<string>> activity;

        for (const auto& [id, customer] : customers) {
            cohorts[customer.signupMonth].insert(id);
        }

        for (const auto& event : usage) {
            activity[event.customerId].insert(event.month);
        }

        map<string, map<int, double>> result;

        for (const auto& [cohort, ids] : cohorts) {
            int year = stoi(cohort.substr(0, 4));
            int month = stoi(cohort.substr(5, 2));

            for (int offset = 0; offset < 12; ++offset) {
                int absoluteMonth = year * 12 + month - 1 + offset;
                int targetYear = absoluteMonth / 12;
                int targetMonth = absoluteMonth % 12 + 1;

                ostringstream key;
                key << targetYear << "-"
                    << setw(2) << setfill('0') << targetMonth;

                size_t retained = 0;

                for (const auto& id : ids) {
                    if (offset == 0 ||
                        activity[id].count(key.str())) {
                        ++retained;
                    }
                }

                result[cohort][offset] =
                    100.0 * retained / ids.size();
            }
        }

        return result;
    }

    PMFReport evaluate(
        const string& cohortMonth,
        const string& activityMonth,
        size_t minimumSurveySample = 40
    ) const {
        if (minimumSurveySample == 0) {
            throw ValidationError("Survey sample minimum must be positive.");
        }

        PMFReport report;

        report.ellis = seanEllis();
        report.retention = retention(cohortMonth, activityMonth);
        report.organic = organicAcquisition();
        report.qualitative = qualitativeStrength();

        for (const auto& [id, customer] : customers) {
            report.monthlyRevenue += customer.monthlyRevenue;

            if (customer.active) {
                ++report.activeCustomers;
            }
        }

        bool surveyPassed =
            report.ellis.status == CheckStatus::Pass &&
            report.ellis.sampleSize >= minimumSurveySample;

        bool retentionPassed =
            report.retention.value >= 40 &&
            report.retention.sampleSize > 0;

        bool organicPassed =
            report.organic.status == CheckStatus::Pass;

        bool qualitativePassed =
            report.qualitative.status == CheckStatus::Pass;

        bool activePassed = report.activeCustomers > 0;

        int passed = surveyPassed + retentionPassed +
                     organicPassed + qualitativePassed +
                     activePassed;

        if (surveyPassed && retentionPassed && passed >= 4) {
            report.classification = "STRONG_PMF_EVIDENCE";
        } else if (passed >= 3) {
            report.classification = "EMERGING_PMF_EVIDENCE";
        } else {
            report.classification = "PMF_NOT_VALIDATED";
        }

        return report;
    }
};

string statusName(CheckStatus status) {
    switch (status) {
        case CheckStatus::Pass: return "PASS";
        case CheckStatus::Fail: return "FAIL";
        default: return "INSUFFICIENT_EVIDENCE";
    }
}

void printMetric(const string& name, const MetricResult& metric) {
    cout << left << setw(22) << name
         << right << setw(8) << fixed << setprecision(2)
         << metric.value << "%"
         << " | Sample: " << metric.sampleSize
         << " | " << statusName(metric.status) << '\n';
}

int main() {
    try {
        PMFEngine engine;

        engine.addCustomer({
            "C001", "2026-01", AcquisitionChannel::Organic,
            true, 999, 3
        });

        engine.addCustomer({
            "C002", "2026-01", AcquisitionChannel::Paid,
            true, 499, 1
        });

        engine.addCustomer({
            "C003", "2026-02", AcquisitionChannel::Referral,
            true, 999, 4
        });

        engine.addCustomer({
            "C004", "2026-02", AcquisitionChannel::Paid,
            false, 0, 0
        });

        engine.addCustomer({
            "C005", "2026-03", AcquisitionChannel::WordOfMouth,
            true, 1499, 2
        });

        engine.addUsage({"C001", "2026-01", "core_action"});
        engine.addUsage({"C001", "2026-03", "core_action"});
        engine.addUsage({"C002", "2026-01", "core_action"});
        engine.addUsage({"C003", "2026-03", "core_action"});
        engine.addUsage({"C005", "2026-03", "core_action"});

        engine.addSurvey({"R001", SurveyAnswer::VeryDisappointed});
        engine.addSurvey({"R002", SurveyAnswer::VeryDisappointed});
        engine.addSurvey({"R003", SurveyAnswer::SomewhatDisappointed});
        engine.addSurvey({"R004", SurveyAnswer::NotDisappointed});
        engine.addSurvey({"R005", SurveyAnswer::VeryDisappointed});

        engine.addSignal({
            "C001", SignalType::WorkflowDependency,
            5, "Customer depends on the product daily."
        });

        engine.addSignal({
            "C003", SignalType::Referral,
            4, "Customer introduced several colleagues."
        });

        engine.addSignal({
            "C005", SignalType::WillingnessToPay,
            5, "Customer accepted the higher subscription price."
        });

        PMFReport report = engine.evaluate(
            "2026-01", "2026-03", 5
        );

        cout << "\nPRODUCT-MARKET FIT REPORT\n";
        cout << string(65, '=') << '\n';

        printMetric("Sean Ellis score", report.ellis);
        printMetric("Cohort retention", report.retention);
        printMetric("Organic acquisition", report.organic);
        printMetric("Qualitative strength", report.qualitative);

        cout << "\nActive customers: " << report.activeCustomers << '\n';
        cout << "Monthly revenue: " << report.monthlyRevenue << '\n';

        cout << "Classification: "
             << report.classification << '\n';

        cout << "\nCOHORT RETENTION TABLE\n";

        auto cohorts = engine.cohortRetention();

        for (const auto& [cohort, months] : cohorts) {
            cout << cohort << ": ";

            for (const auto& [month, value] : months) {
                cout << "M" << month << "="
                     << fixed << setprecision(1)
                     << value << "% ";
            }

            cout << '\n';
        }

        // Validation: invalid duplicate customers must be rejected.
        try {
            engine.addCustomer({
                "C001", "2026-01", AcquisitionChannel::Paid,
                true, 100, 0
            });
            throw runtime_error("Duplicate validation failed.");
        } catch (const ValidationError&) {
            cout << "\nDuplicate customer correctly rejected.\n";
        }

        return 0;

    } catch (const exception& error) {
        cerr << "PMF engine failure: " << error.what() << '\n';
        return 1;
    }
}
