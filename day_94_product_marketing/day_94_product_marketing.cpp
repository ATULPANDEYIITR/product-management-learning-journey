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

enum class CampaignStatus {
    Draft,
    Approved,
    Active,
    Paused,
    Completed
};

enum class Channel {
    Email,
    Social,
    Search,
    Content,
    Webinar
};

enum class ReviewDecision {
    NotReviewed,
    Approved,
    Rejected
};

struct Product {
    string id;
    string name;
    string valueProposition;
    string differentiator;
    double price;
};

struct Persona {
    string id;
    string name;
    string industry;
    string jobRole;
    string painPoint;
    string motivation;
};

struct MarketingMessage {
    string id;
    string productId;
    string personaId;
    string headline;
    string coreMessage;
    string callToAction;
    string proofPoint;
};

struct Customer {
    string id;
    string company;
    string personaId;
    double engagement;
    double annualRevenue;
};

struct CampaignMetrics {
    long long impressions = 0;
    long long clicks = 0;
    long long leads = 0;
    long long conversions = 0;
    double revenue = 0.0;
};

struct Campaign {
    string id;
    string name;
    string productId;
    string personaId;
    string messageId;

    set<Channel> channels;

    double budget = 0.0;
    double spent = 0.0;

    CampaignStatus status = CampaignStatus::Draft;
    CampaignMetrics metrics;
};

struct Policy {
    int minimumConversionRatePercent = 10;
    double minimumROAS = 1.0;
    double maximumBudgetUtilization = 1.0;
    long long minimumImpressions = 1000;
    bool requireApproval = true;
    bool requireMessageConsistency = true;
};

struct Evaluation {
    bool eligible = false;
    vector<string> reasons;
    double ctr = 0.0;
    double conversionRate = 0.0;
    double roas = 0.0;
    double budgetUtilization = 0.0;
};

class MarketingException : public runtime_error {
public:
    explicit MarketingException(const string& message)
        : runtime_error(message) {}
};

class MarketingEngine {
private:
    map<string, Product> products;
    map<string, Persona> personas;
    map<string, MarketingMessage> messages;
    map<string, Customer> customers;
    map<string, Campaign> campaigns;

    Policy policy;

    static bool validText(const string& value) {
        return !value.empty() &&
            value.find_first_not_of(" \t\n\r") != string::npos;
    }

    static void require(bool condition, const string& message) {
        if (!condition) {
            throw MarketingException(message);
        }
    }

    static string statusName(CampaignStatus status) {
        switch (status) {
            case CampaignStatus::Draft: return "DRAFT";
            case CampaignStatus::Approved: return "APPROVED";
            case CampaignStatus::Active: return "ACTIVE";
            case CampaignStatus::Paused: return "PAUSED";
            case CampaignStatus::Completed: return "COMPLETED";
        }
        return "UNKNOWN";
    }

public:
    explicit MarketingEngine(Policy configuration)
        : policy(configuration) {}

    void addProduct(const Product& product) {
        require(validText(product.id), "Invalid product ID");
        require(validText(product.name), "Invalid product name");
        require(validText(product.valueProposition),
                "Missing product value proposition");
        require(product.price >= 0, "Negative product price");

        require(!products.count(product.id), "Duplicate product");

        products.emplace(product.id, product);
    }

    void addPersona(const Persona& persona) {
        require(validText(persona.id), "Invalid persona ID");
        require(validText(persona.painPoint), "Missing pain point");
        require(!personas.count(persona.id), "Duplicate persona");

        personas.emplace(persona.id, persona);
    }

    void addCustomer(const Customer& customer) {
        require(personas.count(customer.personaId),
                "Customer persona does not exist");

        require(customer.engagement >= 0 &&
                customer.engagement <= 100,
                "Engagement score outside valid range");

        require(customer.annualRevenue >= 0,
                "Invalid annual revenue");

        require(!customers.count(customer.id),
                "Duplicate customer");

        customers.emplace(customer.id, customer);
    }

    void addMessage(const MarketingMessage& message) {
        require(products.count(message.productId),
                "Unknown message product");

        require(personas.count(message.personaId),
                "Unknown message persona");

        require(validText(message.headline), "Missing headline");
        require(validText(message.coreMessage), "Missing core message");
        require(validText(message.callToAction), "Missing CTA");
        require(validText(message.proofPoint), "Missing proof point");

        require(!messages.count(message.id), "Duplicate message");

        messages.emplace(message.id, message);
    }

    void addCampaign(const Campaign& campaign) {
        require(!campaigns.count(campaign.id), "Duplicate campaign");

        require(products.count(campaign.productId),
                "Unknown campaign product");

        require(personas.count(campaign.personaId),
                "Unknown campaign persona");

        require(messages.count(campaign.messageId),
                "Unknown campaign message");

        require(campaign.budget > 0, "Campaign budget must be positive");

        require(!campaign.channels.empty(),
                "Campaign requires at least one channel");

        if (policy.requireMessageConsistency) {
            const auto& message = messages.at(campaign.messageId);

            require(message.productId == campaign.productId,
                    "Message product does not match campaign");

            require(message.personaId == campaign.personaId,
                    "Message persona does not match campaign");
        }

        campaigns.emplace(campaign.id, campaign);
    }

    void transition(
        const string& id,
        CampaignStatus next
    ) {
        require(campaigns.count(id), "Campaign not found");

        Campaign& campaign = campaigns.at(id);

        bool allowed = false;

        switch (campaign.status) {
            case CampaignStatus::Draft:
                allowed = next == CampaignStatus::Approved;
                break;

            case CampaignStatus::Approved:
                allowed = next == CampaignStatus::Active;
                break;

            case CampaignStatus::Active:
                allowed = next == CampaignStatus::Paused ||
                          next == CampaignStatus::Completed;
                break;

            case CampaignStatus::Paused:
                allowed = next == CampaignStatus::Active ||
                          next == CampaignStatus::Completed;
                break;

            case CampaignStatus::Completed:
                allowed = false;
                break;
        }

        require(allowed, "Invalid campaign state transition");

        campaign.status = next;
    }

    void allocateBudget(const string& id, double amount) {
        require(campaigns.count(id), "Campaign not found");
        require(amount > 0, "Spend must be positive");

        Campaign& campaign = campaigns.at(id);

        require(campaign.status == CampaignStatus::Active,
                "Only active campaigns can spend");

        require(campaign.spent + amount <= campaign.budget,
                "Campaign budget exceeded");

        campaign.spent += amount;
    }

    void recordMetrics(
        const string& id,
        const CampaignMetrics& incoming
    ) {
        require(campaigns.count(id), "Campaign not found");

        Campaign& campaign = campaigns.at(id);

        require(campaign.status == CampaignStatus::Active,
                "Campaign is not active");

        require(incoming.impressions >= 0 &&
                incoming.clicks >= 0 &&
                incoming.leads >= 0 &&
                incoming.conversions >= 0 &&
                incoming.revenue >= 0,
                "Negative performance values");

        require(incoming.clicks <= incoming.impressions,
                "Clicks exceed impressions");

        require(incoming.leads <= incoming.clicks,
                "Leads exceed clicks");

        require(incoming.conversions <= incoming.leads,
                "Conversions exceed leads");

        campaign.metrics.impressions += incoming.impressions;
        campaign.metrics.clicks += incoming.clicks;
        campaign.metrics.leads += incoming.leads;
        campaign.metrics.conversions += incoming.conversions;
        campaign.metrics.revenue += incoming.revenue;
    }

    Evaluation evaluate(const string& id) const {
        require(campaigns.count(id), "Campaign not found");

        const Campaign& campaign = campaigns.at(id);
        const CampaignMetrics& m = campaign.metrics;

        Evaluation result;

        result.ctr = m.impressions
            ? static_cast<double>(m.clicks) / m.impressions : 0.0;

        result.conversionRate = m.leads
            ? static_cast<double>(m.conversions) / m.leads : 0.0;

        result.roas = campaign.spent
            ? m.revenue / campaign.spent : 0.0;

        result.budgetUtilization = campaign.budget
            ? campaign.spent / campaign.budget : 0.0;

        auto reject = [&](const string& reason) {
            result.reasons.push_back(reason);
        };

        if (campaign.status != CampaignStatus::Active) {
            reject("Campaign is not active");
        }

        if (policy.requireApproval &&
            campaign.status == CampaignStatus::Draft) {
            reject("Approval is required");
        }

        if (m.impressions < policy.minimumImpressions) {
            reject("Insufficient impression volume");
        }

        if (result.conversionRate <
            policy.minimumConversionRatePercent / 100.0) {
            reject("Conversion rate below policy threshold");
        }

        if (result.roas < policy.minimumROAS) {
            reject("Return on advertising spend below threshold");
        }

        if (result.budgetUtilization >
            policy.maximumBudgetUtilization) {
            reject("Budget utilization exceeds permitted level");
        }

        result.eligible = result.reasons.empty();

        return result;
    }

    map<string, vector<Customer>> segmentCustomers() const {
        map<string, vector<Customer>> segments;

        for (const auto& entry : customers) {
            const Customer& customer = entry.second;

            string segment;

            if (customer.engagement >= 75) {
                segment = "HIGH_ENGAGEMENT";
            } else if (customer.engagement >= 40) {
                segment = "MEDIUM_ENGAGEMENT";
            } else {
                segment = "LOW_ENGAGEMENT";
            }

            segments[segment].push_back(customer);
        }

        return segments;
    }

    void printReport(const string& id) const {
        require(campaigns.count(id), "Campaign not found");

        const Campaign& campaign = campaigns.at(id);
        const Evaluation result = evaluate(id);

        cout << fixed << setprecision(4);

        cout << "\n========== CAMPAIGN REPORT ==========\n";
        cout << "Campaign: " << campaign.name << '\n';
        cout << "Status: " << statusName(campaign.status) << '\n';
        cout << "Budget: " << campaign.budget << '\n';
        cout << "Spent: " << campaign.spent << '\n';
        cout << "Remaining: "
             << campaign.budget - campaign.spent << '\n';

        cout << "CTR: " << result.ctr << '\n';
        cout << "Conversion rate: "
             << result.conversionRate << '\n';
        cout << "ROAS: " << result.roas << '\n';

        cout << "Merge-independent campaign eligibility: "
             << (result.eligible ? "PASS" : "FAIL") << '\n';

        for (const string& reason : result.reasons) {
            cout << "Issue: " << reason << '\n';
        }

        cout << "=====================================\n";
    }

    void printSegments() const {
        cout << "\nCUSTOMER SEGMENTATION\n";

        for (const auto& segment : segmentCustomers()) {
            cout << segment.first << ": "
                 << segment.second.size()
                 << " customers\n";
        }
    }
};

int main() {
    try {
        Policy policy;

        policy.minimumConversionRatePercent = 10;
        policy.minimumROAS = 1.0;
        policy.maximumBudgetUtilization = 1.0;
        policy.minimumImpressions = 1000;

        MarketingEngine engine(policy);

        engine.addProduct({
            "P-001",
            "Enterprise Cloud Analytics",
            "Centralized analytics for enterprise operations",
            "Integrated governance",
            120000
        });

        engine.addPersona({
            "PERSONA-001",
            "Enterprise IT Director",
            "Technology",
            "IT Director",
            "Fragmented reporting",
            "Operational visibility"
        });

        engine.addCustomer({
            "C-001",
            "Northstar Technologies",
            "PERSONA-001",
            85,
            50000000
        });

        engine.addCustomer({
            "C-002",
            "Orion Systems",
            "PERSONA-001",
            35,
            15000000
        });

        engine.addMessage({
            "MSG-001",
            "P-001",
            "PERSONA-001",
            "Improve enterprise analytics",
            "Centralize operational reporting",
            "Request a demonstration",
            "Integrated governance capabilities"
        });

        Campaign campaign;

        campaign.id = "CAM-001";
        campaign.name = "Enterprise Product Launch";
        campaign.productId = "P-001";
        campaign.personaId = "PERSONA-001";
        campaign.messageId = "MSG-001";
        campaign.channels = {
            Channel::Email,
            Channel::Webinar,
            Channel::Content
        };
        campaign.budget = 50000;

        engine.addCampaign(campaign);

        engine.transition("CAM-001", CampaignStatus::Approved);
        engine.transition("CAM-001", CampaignStatus::Active);

        engine.allocateBudget("CAM-001", 12000);

        CampaignMetrics metrics;

        metrics.impressions = 50000;
        metrics.clicks = 2500;
        metrics.leads = 400;
        metrics.conversions = 40;
        metrics.revenue = 160000;

        engine.recordMetrics("CAM-001", metrics);

        engine.printReport("CAM-001");
        engine.printSegments();

        // Test the budget enforcement mechanism.
        try {
            engine.allocateBudget("CAM-001", 50000);
        } catch (const MarketingException& error) {
            cout << "\nEXPECTED FAILURE: "
                 << error.what() << '\n';
        }

        // Test the state transition mechanism.
        try {
            engine.transition("CAM-001", CampaignStatus::Draft);
        } catch (const MarketingException& error) {
            cout << "EXPECTED STATE FAILURE: "
                 << error.what() << '\n';
        }

        return 0;

    } catch (const exception& error) {
        cerr << "SYSTEM ERROR: " << error.what() << '\n';
        return 1;
    }
}
