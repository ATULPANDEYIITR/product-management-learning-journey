#include <algorithm>
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

/*
 * AI Product Management: ML Product Readiness Assessment
 *
 * Independent C++17 implementation.
 * Evaluates data quality, model performance, operational
 * readiness, fairness, privacy, and production safeguards.
 */

struct AssessmentInput {
    long long dataRows;
    double missingRate;
    double labelCoverage;
    double baselineAuc;
    double candidateAuc;
    double driftScore;
    double latencyMs;
    double fairnessGap;
    bool monitoringEnabled;
    bool privacyApproved;
    bool rollbackEnabled;
};

struct Check {
    string name;
    bool passed;
    string recommendation;
};

struct AssessmentResult {
    vector<Check> checks;
    int score;
    string decision;
};

bool parseBoolean(const string& value) {
    string normalized = value;

    transform(
        normalized.begin(),
        normalized.end(),
        normalized.begin(),
        [](unsigned char c) {
            return static_cast<char>(tolower(c));
        }
    );

    if (normalized == "true" || normalized == "1" ||
        normalized == "yes") {
        return true;
    }

    if (normalized == "false" || normalized == "0" ||
        normalized == "no") {
        return false;
    }

    throw invalid_argument("Invalid boolean value: " + value);
}

vector<string> splitCSV(const string& line) {
    vector<string> values;
    stringstream stream(line);
    string value;

    while (getline(stream, value, ',')) {
        values.push_back(value);
    }

    if (!line.empty() && line.back() == ',') {
        values.emplace_back();
    }

    return values;
}

double parseNumber(const string& value) {
    if (value.empty()) {
        throw invalid_argument("Numeric field cannot be empty.");
    }

    size_t processed = 0;
    double result = stod(value, &processed);

    if (processed != value.size() || !isfinite(result)) {
        throw invalid_argument("Invalid numeric value: " + value);
    }

    return result;
}

AssessmentInput parseInput(const string& line) {
    vector<string> values = splitCSV(line);

    if (values.size() != 11) {
        throw invalid_argument(
            "Exactly 11 comma-separated values are required."
        );
    }

    double rows = parseNumber(values[0]);

    if (rows < 0 || rows > 9007199254740991.0 ||
        floor(rows) != rows) {
        throw invalid_argument(
            "Data rows must be a non-negative integer."
        );
    }

    AssessmentInput input{
        static_cast<long long>(rows),
        parseNumber(values[1]),
        parseNumber(values[2]),
        parseNumber(values[3]),
        parseNumber(values[4]),
        parseNumber(values[5]),
        parseNumber(values[6]),
        parseNumber(values[7]),
        parseBoolean(values[8]),
        parseBoolean(values[9]),
        parseBoolean(values[10])
    };

    return input;
}

void validate(const AssessmentInput& input) {
    array<double, 6> rates = {
        input.missingRate,
        input.labelCoverage,
        input.baselineAuc,
        input.candidateAuc,
        input.driftScore,
        input.fairnessGap
    };

    for (double value : rates) {
        if (value < 0.0 || value > 1.0) {
            throw invalid_argument(
                "Rates and scores must be between 0 and 1."
            );
        }
    }

    if (input.latencyMs < 0.0) {
        throw invalid_argument("Latency cannot be negative.");
    }
}

AssessmentResult assess(const AssessmentInput& input) {
    validate(input);

    vector<Check> checks = {
        {
            "Data volume",
            input.dataRows >= 1000,
            "Collect at least 1,000 representative records."
        },
        {
            "Data completeness",
            input.missingRate <= 0.10,
            "Reduce missing data to 10% or less."
        },
        {
            "Label coverage",
            input.labelCoverage >= 0.80,
            "Improve labeled-data coverage to at least 80%."
        },
        {
            "Model performance",
            input.candidateAuc >= 0.75,
            "Improve candidate model AUC to at least 0.75."
        },
        {
            "Baseline comparison",
            input.candidateAuc >= input.baselineAuc,
            "Investigate candidate performance against baseline."
        },
        {
            "Data drift",
            input.driftScore <= 0.15,
            "Investigate and mitigate data drift."
        },
        {
            "Inference latency",
            input.latencyMs <= 500.0,
            "Optimize inference latency to 500 ms or less."
        },
        {
            "Fairness",
            input.fairnessGap <= 0.10,
            "Investigate subgroup performance disparities."
        },
        {
            "Monitoring",
            input.monitoringEnabled,
            "Implement production monitoring."
        },
        {
            "Privacy approval",
            input.privacyApproved,
            "Complete privacy and data protection review."
        },
        {
            "Rollback readiness",
            input.rollbackEnabled,
            "Implement and test model rollback procedures."
        }
    };

    int score = static_cast<int>(
        count_if(
            checks.begin(),
            checks.end(),
            [](const Check& check) {
                return check.passed;
            }
        )
    );

    bool criticalReady =
        input.candidateAuc >= 0.75 &&
        input.monitoringEnabled &&
        input.privacyApproved &&
        input.rollbackEnabled;

    string decision;

    if (score >= 9 && criticalReady) {
        decision = "READY_FOR_CONTROLLED_RELEASE";
    } else if (score >= 6) {
        decision = "CONDITIONAL_RELEASE";
    } else {
        decision = "NOT_READY";
    }

    return {checks, score, decision};
}

void display(const AssessmentResult& result) {
    cout << "\nAI PRODUCT MANAGEMENT ASSESSMENT\n";
    cout << string(45, '=') << '\n';

    for (const Check& check : result.checks) {
        cout << "[" << (check.passed ? "PASS" : "FAIL")
             << "] " << check.name << '\n';
    }

    cout << "\nReadiness score: "
         << result.score << "/11\n";

    cout << "Decision: " << result.decision << '\n';

    cout << "\nRECOMMENDED ACTIONS\n";

    bool found = false;
    int index = 1;

    for (const Check& check : result.checks) {
        if (!check.passed) {
            found = true;
            cout << index++ << ". "
                 << check.recommendation << '\n';
        }
    }

    if (!found) {
        cout << "All assessment checks passed.\n";
    }
}

int main() {
    try {
        cout << "AI PRODUCT MANAGEMENT - ML READINESS ASSESSMENT\n";

        cout << "Enter 11 comma-separated values:\n";
        cout << "rows,missing,label,baseline_auc,candidate_auc,"
             << "drift,latency,fairness,monitoring,privacy,rollback\n";

        string line;

        if (!getline(cin, line) || line.empty()) {
            throw invalid_argument("Input cannot be empty.");
        }

        AssessmentInput input = parseInput(line);

        AssessmentResult result = assess(input);

        display(result);

        return 0;
    }
    catch (const exception& error) {
        cerr << "Input error: " << error.what() << '\n';
        return 1;
    }
}
