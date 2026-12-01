#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

using namespace std;

/*
 * Go-To-Market Strategy Engine
 * C++17
 *
 * Scenario: Launching a cybersecurity SaaS product
 * for Indian mid-market organizations.
 *
 * Implements:
 * - Market segmentation and scoring
 * - ICP qualification
 * - Positioning
 * - Campaign allocation
 * - Pricing and unit economics
 * - Reviewable launch states
 * - Funnel analytics
 * - Merge-independent commercial eligibility decisions
 */

enum class SegmentType {
    Startup,
    MidMarket,
    Enterprise,
    Government
};

enum class ChannelType {
    Content,
    Search,
    LinkedIn,
    Partnership,
    DirectSales,
    Webinar
};

enum class LaunchState {
    Planned,
    InProgress,
    Completed,
    Blocked
};

string segmentName(SegmentType type) {
    switch (type) {
        case SegmentType::Startup: return "Startup";
        case SegmentType::MidMarket: return "Mid-Market";
        case SegmentType::Enterprise: return "Enterprise";
        case SegmentType::Government: return "Government";
    }

    throw invalid_argument("Unknown segment type.");
}

string channelName(ChannelType type) {
    switch (type) {
        case ChannelType::Content: return "Content";
        case ChannelType::Search: return "Search";
        case ChannelType::LinkedIn: return "LinkedIn";
        case ChannelType::Partnership: return "Partnership";
        case ChannelType::DirectSales: return "Direct Sales";
        case ChannelType::Webinar: return "Webinar";
    }

    throw invalid_argument("Unknown channel.");
}

string stateName(LaunchState state) {
    switch (state) {
        case LaunchState::Planned: return "Planned";
        case LaunchState::InProgress: return "In Progress";
        case LaunchState::Completed: return "Completed";
        case LaunchState::Blocked: return "Blocked";
    }

    throw invalid_argument("Unknown state.");
}

void validateText(const string& value, const string& field) {
    if (value.empty()) {
        throw invalid_argument(field + " cannot be empty.");
    }
}

void validateNonNegative(double value, const string& field) {
    if (!isfinite(value) || value < 0) {
        throw invalid_argument(
            field + " must be finite and non-negative."
        );
    }
}

void validateScore(int score, const string& field) {
    if (score < 1 || score > 10) {
        throw invalid_argument(
            field + " must be between 1 and 10."
        );
    }
}

struct MarketSegment {
    string name;
    SegmentType type;
    long long customerCount;
    double annualContractValue;

    int painIntensity;
    int purchaseReadiness;
    int competition;
    int accessibility;

    void validate() const {
        validateText(name, "Segment name");

        if (customerCount < 0) {
            throw invalid_argument("Negative customer count.");
        }

        validateNonNegative(
            annualContractValue, "Annual contract value"
        );

        validateScore(painIntensity, "Pain intensity");
        validateScore(purchaseReadiness, "Purchase readiness");
        validateScore(competition, "Competition");
        validateScore(accessibility, "Accessibility");
    }

    double marketValue() const {
        return customerCount * annualContractValue;
    }

    double attractiveness() const {
        return
            painIntensity * 0.30 +
            purchaseReadiness * 0.25 +
            accessibility * 0.25 +
            (11 - competition) * 0.20;
    }
};

struct Customer {
    string name;
    string industry;
    int employees;
    double annualRevenue;
    bool securityTeam;
};

class IdealCustomerProfile {
private:
    string industry;
    int minimumEmployees;
    int maximumEmployees;
    double minimumRevenue;
    bool securityTeamRequired;

public:
    IdealCustomerProfile(
        string industry,
        int minimumEmployees,
        int maximumEmployees,
        double minimumRevenue,
        bool securityTeamRequired
    )
        : industry(move(industry)),
          minimumEmployees(minimumEmployees),
          maximumEmployees(maximumEmployees),
          minimumRevenue(minimumRevenue),
          securityTeamRequired(securityTeamRequired) {

        validateText(this->industry, "Industry");

        if (
            minimumEmployees < 0 ||
            maximumEmployees < minimumEmployees
        ) {
            throw invalid_argument("Invalid employee range.");
        }

        validateNonNegative(minimumRevenue, "Minimum revenue");
    }

    bool qualifies(const Customer& customer) const {
        return
            customer.industry == industry &&
            customer.employees >= minimumEmployees &&
            customer.employees <= maximumEmployees &&
            customer.annualRevenue >= minimumRevenue &&
            (
                !securityTeamRequired ||
                customer.securityTeam
            );
    }
};

struct Positioning {
    string category;
    string audience;
    string problem;
    string solution;
    string differentiation;
    vector<string> evidence;

    void validate() const {
        validateText(category, "Category");
        validateText(audience, "Audience");
        validateText(problem, "Problem");
        validateText(solution, "Solution");
        validateText(differentiation, "Differentiation");

        if (evidence.empty()) {
            throw invalid_argument(
                "Positioning requires evidence."
            );
        }
    }

    string statement() const {
        validate();

        return
            "For " + audience + ", " + category +
            " addresses " + problem +
            ". Unlike conventional alternatives, it " +
            differentiation +
            ". The solution delivers " + solution + ".";
    }
};

struct Campaign {
    ChannelType channel;
    double budget;
    int leads;
    double conversionRate;
    double annualRevenuePerCustomer;

    void validate() const {
        validateNonNegative(budget, "Campaign budget");
        validateNonNegative(leads, "Lead count");
        validateNonNegative(
            annualRevenuePerCustomer, "Annual revenue"
        );

        if (
            !isfinite(conversionRate) ||
            conversionRate < 0 ||
            conversionRate > 1
        ) {
            throw invalid_argument(
                "Conversion rate must be between 0 and 1."
            );
        }
    }

    double expectedCustomers() const {
        return leads * conversionRate;
    }

    optional<double> acquisitionCost() const {
        double customers = expectedCustomers();

        if (customers == 0) {
            return nullopt;
        }

        return budget / customers;
    }

    double expectedRevenue() const {
        return expectedCustomers() * annualRevenuePerCustomer;
    }

    double ROI() const {
        if (budget == 0) {
            return expectedRevenue() > 0
                ? numeric_limits<double>::infinity()
                : 0.0;
        }

        return (expectedRevenue() - budget) / budget;
    }
};

class PricingTier {
private:
    string name;
    double monthlyPrice;
    double annualDiscount;
    double onboardingFee;
    double monthlyCost;

public:
    PricingTier(
        string name,
        double monthlyPrice,
        double annualDiscount,
        double onboardingFee,
        double monthlyCost
    )
        : name(move(name)),
          monthlyPrice(monthlyPrice),
          annualDiscount(annualDiscount),
          onboardingFee(onboardingFee),
          monthlyCost(monthlyCost) {

        validateText(this->name, "Pricing tier");

        if (monthlyPrice <= 0 || !isfinite(monthlyPrice)) {
            throw invalid_argument("Invalid monthly price.");
        }

        if (
            annualDiscount < 0 ||
            annualDiscount >= 1 ||
            !isfinite(annualDiscount)
        ) {
            throw invalid_argument("Invalid annual discount.");
        }

        validateNonNegative(onboardingFee, "Onboarding fee");
        validateNonNegative(monthlyCost, "Monthly cost");

        if (monthlyCost > monthlyPrice) {
            throw invalid_argument(
                "Monthly cost exceeds monthly price."
            );
        }
    }

    double annualContractValue() const {
        return monthlyPrice * 12 * (1 - annualDiscount)
            + onboardingFee;
    }

    double grossMargin() const {
        return (monthlyPrice - monthlyCost) / monthlyPrice;
    }

    string getName() const {
        return name;
    }

    double getMonthlyPrice() const {
        return monthlyPrice;
    }
};

struct LaunchTask {
    string id;
    string title;
    string owner;
    optional<string> dependency;
    LaunchState state = LaunchState::Planned;
};

class LaunchManager {
private:
    unordered_map<string, LaunchTask> tasks;

    void detectCycle(
        const string& id,
        set<string>& visiting,
        set<string>& visited
    ) const {
        if (visiting.count(id)) {
            throw invalid_argument(
                "Circular launch dependency detected."
            );
        }

        if (visited.count(id)) {
            return;
        }

        visiting.insert(id);

        const LaunchTask& task = tasks.at(id);

        if (task.dependency) {
            detectCycle(
                *task.dependency, visiting, visited
            );
        }

        visiting.erase(id);
        visited.insert(id);
    }

public:
    void addTask(LaunchTask task) {
        validateText(task.id, "Task ID");
        validateText(task.title, "Task title");
        validateText(task.owner, "Task owner");

        if (tasks.count(task.id)) {
            throw invalid_argument("Duplicate task ID.");
        }

        tasks.emplace(task.id, move(task));
    }

    void validateDependencies() const {
        for (const auto& entry : tasks) {
            if (
                entry.second.dependency &&
                !tasks.count(*entry.second.dependency)
            ) {
                throw invalid_argument(
                    "Unknown launch dependency."
                );
            }
        }

        set<string> visiting;
        set<string> visited;

        for (const auto& entry : tasks) {
            detectCycle(entry.first, visiting, visited);
        }
    }

    void completeTask(const string& id) {
        auto it = tasks.find(id);

        if (it == tasks.end()) {
            throw out_of_range("Task does not exist.");
        }

        LaunchTask& task = it->second;

        if (task.state == LaunchState::Completed) {
            return;
        }

        if (task.dependency) {
            const LaunchTask& dependency =
                tasks.at(*task.dependency);

            if (dependency.state != LaunchState::Completed) {
                throw invalid_argument(
                    "Task dependency is incomplete."
                );
            }
        }

        task.state = LaunchState::Completed;
    }

    double completionRate() const {
        if (tasks.empty()) {
            return 0;
        }

        int completed = 0;

        for (const auto& entry : tasks) {
            if (
                entry.second.state == LaunchState::Completed
            ) {
                ++completed;
            }
        }

        return 100.0 * completed / tasks.size();
    }

    void printTasks() const {
        for (const auto& entry : tasks) {
            const auto& task = entry.second;

            cout << task.id << " | "
                 << task.title << " | "
                 << stateName(task.state) << '\n';
        }
    }
};

struct Funnel {
    long long impressions;
    long long visitors;
    long long leads;
    long long qualifiedLeads;
    long long opportunities;
    long long customers;

    double revenue;
    double marketingSpend;

    void validate() const {
        vector<long long> values = {
            impressions,
            visitors,
            leads,
            qualifiedLeads,
            opportunities,
            customers
        };

        for (long long value : values) {
            if (value < 0) {
                throw invalid_argument(
                    "Negative funnel count."
                );
            }
        }

        if (
            visitors > impressions ||
            leads > visitors ||
            qualifiedLeads > leads ||
            opportunities > qualifiedLeads ||
            customers > opportunities
        ) {
            throw invalid_argument(
                "Funnel stages are inconsistent."
            );
        }

        validateNonNegative(revenue, "Revenue");
        validateNonNegative(marketingSpend, "Marketing spend");
    }

    static double rate(double numerator, double denominator) {
        return denominator == 0 ? 0 : numerator / denominator;
    }

    void printReport() const {
        validate();

        cout << fixed << setprecision(2);

        cout << "Impression-to-visitor: "
             << rate(visitors, impressions) * 100 << "%\n";

        cout << "Visitor-to-lead: "
             << rate(leads, visitors) * 100 << "%\n";

        cout << "Lead qualification: "
             << rate(qualifiedLeads, leads) * 100 << "%\n";

        cout << "Opportunity conversion: "
             << rate(opportunities, qualifiedLeads) * 100
             << "%\n";

        cout << "Customer conversion: "
             << rate(customers, opportunities) * 100
             << "%\n";

        if (customers > 0) {
            cout << "CAC: INR "
                 << marketingSpend / customers << '\n';
        } else {
            cout << "CAC: Not available\n";
        }

        cout << "Revenue: INR " << revenue << '\n';
    }
};

class GTMEngine {
private:
    string product;
    double budget;

    vector<MarketSegment> segments;
    vector<Campaign> campaigns;
    vector<PricingTier> pricing;

public:
    GTMEngine(string product, double budget)
        : product(move(product)), budget(budget) {

        validateText(this->product, "Product");

        if (budget <= 0 || !isfinite(budget)) {
            throw invalid_argument("Invalid total budget.");
        }
    }

    void addSegment(const MarketSegment& segment) {
        segment.validate();
        segments.push_back(segment);
    }

    void addCampaign(const Campaign& campaign) {
        campaign.validate();

        campaigns.push_back(campaign);
        validateBudget();
    }

    void addPricing(const PricingTier& tier) {
        pricing.push_back(tier);
    }

    void validateBudget() const {
        double allocated = 0;

        for (const Campaign& campaign : campaigns) {
            allocated += campaign.budget;
        }

        if (allocated > budget + 0.001) {
            throw invalid_argument(
                "Campaign budgets exceed approved budget."
            );
        }
    }

    vector<MarketSegment> rankedSegments() const {
        vector<MarketSegment> result = segments;

        stable_sort(
            result.begin(),
            result.end(),
            [](const MarketSegment& a, const MarketSegment& b) {
                return a.attractiveness() > b.attractiveness();
            }
        );

        return result;
    }

    void printMarketReport() const {
        cout << "\nMARKET PRIORITIES\n";

        for (const auto& segment : rankedSegments()) {
            cout << segment.name
                 << " | Score: "
                 << fixed << setprecision(2)
                 << segment.attractiveness()
                 << " | Market value: INR "
                 << segment.marketValue()
                 << '\n';
        }
    }

    void printCampaignReport() const {
        cout << "\nCHANNEL PERFORMANCE\n";

        for (const Campaign& campaign : campaigns) {
            cout << channelName(campaign.channel) << '\n';

            cout << "  Budget: INR "
                 << campaign.budget << '\n';

            cout << "  Expected customers: "
                 << campaign.expectedCustomers() << '\n';

            auto cac = campaign.acquisitionCost();

            if (cac) {
                cout << "  CAC: INR " << *cac << '\n';
            } else {
                cout << "  CAC: Not available\n";
            }

            cout << "  Expected revenue: INR "
                 << campaign.expectedRevenue() << '\n';

            cout << "  Marketing ROI: "
                 << campaign.ROI() * 100 << "%\n";
        }
    }

    void printPricingReport() const {
        cout << "\nPRICING ARCHITECTURE\n";

        for (const PricingTier& tier : pricing) {
            cout << tier.getName()
                 << " | Monthly: INR "
                 << tier.getMonthlyPrice()
                 << " | ACV: INR "
                 << tier.annualContractValue()
                 << " | Gross margin: "
                 << tier.grossMargin() * 100
                 << "%\n";
        }
    }
};

int main() {
    try {
        cout << "GO-TO-MARKET STRATEGY ENGINE\n";
        cout << "====================================\n";

        GTMEngine engine(
            "SentinelSphere",
            2000000
        );

        engine.addSegment({
            "Indian Mid-Market Technology",
            SegmentType::MidMarket,
            12000,
            450000,
            9, 8, 6, 9
        });

        engine.addSegment({
            "Large Enterprises",
            SegmentType::Enterprise,
            2500,
            1800000,
            9, 7, 8, 6
        });

        engine.addSegment({
            "Technology Startups",
            SegmentType::Startup,
            18000,
            150000,
            7, 7, 7, 9
        });

        engine.addSegment({
            "Government Organizations",
            SegmentType::Government,
            1500,
            2500000,
            9, 5, 8, 4
        });

        engine.printMarketReport();

        Positioning positioning{
            "Cloud Security and Attack Surface Management",
            "Indian mid-market technology companies",
            "limited visibility into exposed digital assets",
            "continuous asset discovery and prioritized risk visibility",
            "connects exposure discovery with actionable risk prioritization",
            {
                "Measured asset discovery coverage",
                "Documented remediation outcomes"
            }
        };

        cout << "\nPOSITIONING\n";
        cout << positioning.statement() << '\n';

        IdealCustomerProfile icp(
            "technology",
            100,
            2000,
            50000000,
            true
        );

        vector<Customer> accounts = {
            {
                "Alpha Technologies",
                "technology",
                450,
                250000000,
                true
            },
            {
                "Beta Startup",
                "technology",
                30,
                10000000,
                false
            },
            {
                "Gamma Systems",
                "technology",
                1200,
                800000000,
                true
            }
        };

        cout << "\nICP QUALIFICATION\n";

        for (const Customer& customer : accounts) {
            cout << customer.name << ": "
                 << (
                    icp.qualifies(customer)
                        ? "QUALIFIED"
                        : "NOT QUALIFIED"
                 ) << '\n';
        }

        engine.addCampaign({
            ChannelType::LinkedIn,
            400000, 800, 0.025, 450000
        });

        engine.addCampaign({
            ChannelType::Content,
            250000, 500, 0.03, 450000
        });

        engine.addCampaign({
            ChannelType::Partnership,
            450000, 300, 0.08, 450000
        });

        engine.addCampaign({
            ChannelType::DirectSales,
            500000, 200, 0.12, 450000
        });

        engine.addCampaign({
            ChannelType::Webinar,
            200000, 400, 0.04, 450000
        });

        engine.addCampaign({
            ChannelType::Search,
            200000, 600, 0.02, 450000
        });

        engine.printCampaignReport();

        engine.addPricing(PricingTier(
            "Professional", 25000, 0.10, 50000, 9000
        ));

        engine.addPricing(PricingTier(
            "Business", 45000, 0.12, 100000, 14000
        ));

        engine.addPricing(PricingTier(
            "Enterprise", 120000, 0.15, 250000, 36000
        ));

        engine.printPricingReport();

        LaunchManager launch;

        launch.addTask({
            "research",
            "Customer interviews",
            "Product Marketing",
            nullopt
        });

        launch.addTask({
            "icp",
            "ICP validation",
            "Sales Strategy",
            string("research")
        });

        launch.addTask({
            "pilot",
            "Pilot deployment",
            "Engineering",
            string("icp")
        });

        launch.addTask({
            "messaging",
            "Positioning validation",
            "Marketing",
            string("icp")
        });

        launch.addTask({
            "enablement",
            "Sales enablement",
            "Sales Operations",
            string("pilot")
        });

        launch.addTask({
            "launch",
            "Public launch",
            "Marketing",
            string("enablement")
        });

        launch.validateDependencies();

        cout << "\nLAUNCH EXECUTION\n";

        for (const string& id : {
            "research",
            "icp",
            "pilot",
            "messaging",
            "enablement",
            "launch"
        }) {
            launch.completeTask(id);
        }

        launch.printTasks();

        cout << "Launch completion: "
             << launch.completionRate() << "%\n";

        Funnel funnel{
            250000,
            15000,
            1200,
            360,
            120,
            24,
            10800000,
            2000000
        };

        cout << "\nFUNNEL PERFORMANCE\n";
        funnel.printReport();

        cout << "\nSTRATEGY EXECUTION COMPLETED\n";

    } catch (const exception& error) {
        cerr << "Execution error: "
             << error.what() << '\n';

        return 1;
    }

    return 0;
}
