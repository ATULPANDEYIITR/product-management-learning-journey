#include <iostream>
#include <iomanip>
#include <array>
#include <string>
#include <limits>
#include <stdexcept>
#include <numeric>
#include <vector>

using namespace std;

/*
 * Responsible AI Product Management
 * Bias, fairness, explainability, privacy, safety and governance.
 */

class ResponsibleAIAssessor {
private:
    static constexpr int COUNT = 6;
    static constexpr double THRESHOLD = 70.0;
    static constexpr double BLOCK_THRESHOLD = 50.0;
    static constexpr double APPROVAL_THRESHOLD = 80.0;

    const array<string, COUNT> dimensions = {
        "Bias",
        "Fairness",
        "Explainability",
        "Privacy",
        "Safety",
        "Governance"
    };

    array<double, COUNT> scores{};
    array<bool, COUNT> evidence{};

    double averageScore = 0.0;

    vector<string> missingEvidence;
    vector<string> weakDimensions;
    vector<string> criticalDimensions;

    string decision;

public:
    void input() {
        cout << "Responsible AI Product Assessment\n";
        cout << "Enter scores between 0 and 100.\n";

        for (int i = 0; i < COUNT; ++i) {
            cout << "\n" << dimensions[i] << " score: ";

            if (!(cin >> scores[i]) ||
                !cin.good() ||
                scores[i] < 0 ||
                scores[i] > 100) {
                throw invalid_argument("Invalid score.");
            }

            string response;

            cout << dimensions[i]
                 << " evidence available? (yes/no): ";

            if (!(cin >> response)) {
                throw invalid_argument("Missing evidence response.");
            }

            if (response == "yes" || response == "YES") {
                evidence[i] = true;
            } else if (response == "no" || response == "NO") {
                evidence[i] = false;
            } else {
                throw invalid_argument("Evidence must be yes or no.");
            }
        }
    }

    void evaluate() {
        double total = accumulate(
            scores.begin(),
            scores.end(),
            0.0
        );

        averageScore = total / COUNT;

        for (int i = 0; i < COUNT; ++i) {
            if (!evidence[i]) {
                missingEvidence.push_back(dimensions[i]);
            }

            if (scores[i] < THRESHOLD) {
                weakDimensions.push_back(dimensions[i]);
            }

            if (scores[i] < BLOCK_THRESHOLD) {
                criticalDimensions.push_back(dimensions[i]);
            }
        }

        if (!missingEvidence.empty() ||
            !criticalDimensions.empty()) {
            decision = "BLOCK";
        } else if (
            averageScore >= APPROVAL_THRESHOLD &&
            weakDimensions.empty()
        ) {
            decision = "APPROVE";
        } else {
            decision = "CONDITIONAL APPROVAL";
        }
    }

    void printList(
        const string& label,
        const vector<string>& items
    ) const {
        cout << label << ": ";

        if (items.empty()) {
            cout << "None\n";
            return;
        }

        for (size_t i = 0; i < items.size(); ++i) {
            if (i > 0) cout << ", ";
            cout << items[i];
        }

        cout << '\n';
    }

    void displayReport() const {
        cout << "\n" << string(60, '=') << '\n';
        cout << "RESPONSIBLE AI PRODUCT ASSESSMENT\n";
        cout << string(60, '=') << '\n';

        cout << fixed << setprecision(2);

        for (int i = 0; i < COUNT; ++i) {
            cout << left << setw(20) << dimensions[i]
                 << " Score: " << right << setw(6) << scores[i]
                 << " Evidence: "
                 << (evidence[i] ? "AVAILABLE" : "MISSING")
                 << '\n';
        }

        cout << string(60, '-') << '\n';

        cout << "Overall Score: "
             << averageScore << "/100\n";

        cout << "Release Decision: "
             << decision << '\n';

        printList("Missing Evidence", missingEvidence);
        printList("Weak Dimensions", weakDimensions);
        printList("Critical Dimensions", criticalDimensions);

        cout << string(60, '=') << '\n';
    }
};

int main() {
    try {
        ResponsibleAIAssessor assessor;

        assessor.input();
        assessor.evaluate();
        assessor.displayReport();

        return 0;

    } catch (const exception& error) {
        cerr << "Assessment error: "
             << error.what() << '\n';

        return 1;
    }
}
