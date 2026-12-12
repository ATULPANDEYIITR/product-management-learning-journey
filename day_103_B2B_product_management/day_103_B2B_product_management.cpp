#include <algorithm>
#include <cctype>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

/*
 * B2B Product Management
 * Enterprise Deal Readiness Assessment
 *
 * Native C++17 implementation.
 */

struct Deal {
    string account;
    string stage;
    double contractValue;
    int salesCycleDays;

    bool economicBuyer;
    bool champion;
    bool procurementComplete;
    bool legalApproved;
};

struct Assessment {
    int score;
    string risk;
    bool contractReady;
    vector<string> recommendations;
};

const map<string, int> VALID_STAGES = {
    {"discovery", 0},
    {"evaluation", 0},
    {"proposal", 15},
    {"negotiation", 15},
    {"closed-won", 15},
    {"closed-lost", 0}
};

string trim(const string& value) {
    const size_t first = value.find_first_not_of(" \t\r\n");

    if (first == string::npos) {
        return "";
    }

    const size_t last = value.find_last_not_of(" \t\r\n");

    return value.substr(first, last - first + 1);
}

string lowercase(string value) {
    transform(
        value.begin(),
        value.end(),
        value.begin(),
        [](unsigned char c) {
            return static_cast<char>(tolower(c));
        }
    );

    return value;
}

bool parseBoolean(const string& value) {
    string normalized = lowercase(trim(value));

    if (normalized == "yes" ||
        normalized == "true" ||
        normalized == "1") {
        return true;
    }

    if (normalized == "no" ||
        normalized == "false" ||
        normalized == "0") {
        return false;
    }

    throw invalid_argument("Boolean values must be yes or no.");
}

double parseDouble(const string& value) {
    size_t position = 0;
    double result;

    try {
        result = stod(value, &position);
    } catch (...) {
        throw invalid_argument("Invalid contract value.");
    }

    if (position != value.size() || !isfinite(result)) {
        throw invalid_argument("Contract value must be finite.");
    }

    return result;
}

int parseInteger(const string& value) {
    size_t position = 0;
    int result;

    try {
        result = stoi(value, &position);
    } catch (...) {
        throw invalid_argument("Invalid sales cycle.");
    }

    if (position != value.size()) {
        throw invalid_argument("Sales cycle must be an integer.");
    }

    return result;
}

Assessment assessDeal(const Deal& deal) {
    if (deal.account.empty() || deal.account.size() > 150) {
        throw invalid_argument("Account must contain 1-150 characters.");
    }

    auto stageIterator = VALID_STAGES.find(deal.stage);

    if (stageIterator == VALID_STAGES.end()) {
        throw invalid_argument("Invalid sales pipeline stage.");
    }

    if (!isfinite(deal.contractValue) || deal.contractValue <= 0) {
        throw invalid_argument("Contract value must be positive.");
    }

    if (deal.salesCycleDays < 1 || deal.salesCycleDays > 730) {
        throw invalid_argument("Sales cycle must be 1-730 days.");
    }

    Assessment result;

    result.contractReady =
        deal.economicBuyer &&
        deal.procurementComplete &&
        deal.legalApproved;

    if (deal.stage == "closed-lost") {
        result.score = 0;
        result.risk = "Closed Lost";
        result.contractReady = false;

        result.recommendations.push_back(
            "Review opportunity loss reasons."
        );

        return result;
    }

    result.score =
        (deal.economicBuyer ? 25 : 0) +
        (deal.champion ? 20 : 0) +
        (deal.procurementComplete ? 20 : 0) +
        (deal.legalApproved ? 20 : 0) +
        stageIterator->second;

    if (result.score >= 75) {
        result.risk = "Low";
    } else if (result.score >= 50) {
        result.risk = "Medium";
    } else {
        result.risk = "High";
    }

    if (!deal.economicBuyer) {
        result.recommendations.push_back(
            "Identify and engage the economic buyer."
        );
    }

    if (!deal.champion) {
        result.recommendations.push_back(
            "Develop an internal enterprise champion."
        );
    }

    if (!deal.procurementComplete) {
        result.recommendations.push_back(
            "Complete enterprise procurement requirements."
        );
    }

    if (!deal.legalApproved) {
        result.recommendations.push_back(
            "Obtain legal and contract approval."
        );
    }

    if (deal.stage == "discovery" ||
        deal.stage == "evaluation") {
        result.recommendations.push_back(
            "Advance technical and business evaluation."
        );
    }

    if (deal.salesCycleDays >= 180) {
        result.recommendations.push_back(
            "Investigate extended sales cycle and blockers."
        );
    }

    if (result.recommendations.empty()) {
        result.recommendations.push_back(
            "Maintain stakeholder alignment and prepare contract execution."
        );
    }

    return result;
}

void printJSON(const Deal& deal, const Assessment& assessment) {
    cout << fixed << setprecision(2);

    cout << "{\n"
         << "  \"account\": \"" << deal.account << "\",\n"
         << "  \"stage\": \"" << deal.stage << "\",\n"
         << "  \"contract_value\": " << deal.contractValue << ",\n"
         << "  \"sales_cycle_days\": " << deal.salesCycleDays << ",\n"
         << "  \"readiness_score\": " << assessment.score << ",\n"
         << "  \"risk\": \"" << assessment.risk << "\",\n"
         << "  \"contract_ready\": "
         << (assessment.contractReady ? "true" : "false") << ",\n"
         << "  \"recommendations\": [";

    for (size_t i = 0; i < assessment.recommendations.size(); ++i) {
        if (i > 0) {
            cout << ",";
        }

        cout << "\n    \"" << assessment.recommendations[i] << "\"";
    }

    cout << "\n  ]\n}\n";
}

int main() {
    try {
        Deal deal;

        string buyer, champion, procurement, legal;

        cout << "Account: ";
        getline(cin, deal.account);

        cout << "Stage: ";
        getline(cin, deal.stage);

        cout << "Contract value: ";
        string value;
        getline(cin, value);
        deal.contractValue = parseDouble(value);

        cout << "Sales cycle days: ";
        string days;
        getline(cin, days);
        deal.salesCycleDays = parseInteger(days);

        cout << "Economic buyer identified (yes/no): ";
        getline(cin, buyer);

        cout << "Internal champion identified (yes/no): ";
        getline(cin, champion);

        cout << "Procurement complete (yes/no): ";
        getline(cin, procurement);

        cout << "Legal approved (yes/no): ";
        getline(cin, legal);

        deal.account = trim(deal.account);
        deal.stage = lowercase(trim(deal.stage));

        deal.economicBuyer = parseBoolean(buyer);
        deal.champion = parseBoolean(champion);
        deal.procurementComplete = parseBoolean(procurement);
        deal.legalApproved = parseBoolean(legal);

        Assessment assessment = assessDeal(deal);

        printJSON(deal, assessment);

        return 0;

    } catch (const exception& error) {
        cerr << "Error: " << error.what() << '\n';
        return 1;
    }
}
