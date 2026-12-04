#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <optional>
#include <stdexcept>
#include <string>
#include <vector>

enum class Strategy {
    CostPlus,
    ValueBased,
    Competitive,
    Freemium,
    Subscription,
    UsageBased
};

enum class BillingPeriod {
    Monthly,
    Annual
};

std::string strategyName(Strategy strategy) {
    switch (strategy) {
        case Strategy::CostPlus: return "Cost-plus";
        case Strategy::ValueBased: return "Value-based";
        case Strategy::Competitive: return "Competitive";
        case Strategy::Freemium: return "Freemium";
        case Strategy::Subscription: return "Subscription";
        case Strategy::UsageBased: return "Usage-based";
    }
    throw std::invalid_argument("Unknown strategy");
}

void requireFiniteNonNegative(double value, const std::string& field) {
    if (!std::isfinite(value) || value < 0) {
        throw std::invalid_argument(field + " must be finite and nonnegative");
    }
}

double roundMoney(double value) {
    if (!std::isfinite(value) || value < 0) {
        throw std::invalid_argument("Invalid calculated price");
    }
    return std::round(value * 100.0) / 100.0;
}

struct Product {
    std::string id;
    std::string name;
    double unitCost;
    double perceivedValue;
    std::vector<double> competitorPrices;
    std::string currency = "INR";

    void validate() const {
        if (id.empty() || name.empty()) {
            throw std::invalid_argument("Product identity is required");
        }

        requireFiniteNonNegative(unitCost, "Unit cost");
        requireFiniteNonNegative(perceivedValue, "Perceived value");

        if (currency.size() != 3 ||
            !std::all_of(currency.begin(), currency.end(),
                [](unsigned char c) { return c >= 'A' && c <= 'Z'; })) {
            throw std::invalid_argument("Currency must be a three-letter uppercase code");
        }

        for (double price : competitorPrices) {
            if (!std::isfinite(price) || price <= 0) {
                throw std::invalid_argument("Competitor prices must be positive");
            }
        }
    }
};

struct PricingResult {
    std::string productId;
    Strategy strategy;
    double price;
    std::string currency;
    std::map<std::string, double> metrics;
};

class PricingEngine {
public:
    PricingResult costPlus(
        const Product& product,
        double markupPercent
    ) const {
        requireFiniteNonNegative(markupPercent, "Markup");

        double price = product.unitCost *
                       (1.0 + markupPercent / 100.0);

        return {
            product.id,
            Strategy::CostPlus,
            roundMoney(price),
            product.currency,
            {
                {"unit_cost", product.unitCost},
                {"markup_percent", markupPercent},
                {"gross_margin_percent",
                    price > 0
                        ? (price - product.unitCost) / price * 100.0
                        : 0.0}
            }
        };
    }

    PricingResult valueBased(
        const Product& product,
        double capturePercent
    ) const {
        if (!std::isfinite(capturePercent) ||
            capturePercent < 0 || capturePercent > 100) {
            throw std::invalid_argument("Invalid value capture percentage");
        }

        double price = product.perceivedValue *
                       capturePercent / 100.0;

        return {
            product.id,
            Strategy::ValueBased,
            roundMoney(price),
            product.currency,
            {
                {"perceived_value", product.perceivedValue},
                {"capture_percent", capturePercent},
                {"customer_retained_value",
                    product.perceivedValue - price}
            }
        };
    }

    PricingResult competitive(
        const Product& product,
        double adjustmentPercent = 0
    ) const {
        if (product.competitorPrices.empty()) {
            throw std::invalid_argument("Competitor data is required");
        }

        if (!std::isfinite(adjustmentPercent)) {
            throw std::invalid_argument("Adjustment must be finite");
        }

        auto prices = product.competitorPrices;
        std::sort(prices.begin(), prices.end());

        const size_t n = prices.size();
        double median = n % 2
            ? prices[n / 2]
            : (prices[n / 2 - 1] + prices[n / 2]) / 2.0;

        double price = median * (1 + adjustmentPercent / 100.0);

        return {
            product.id,
            Strategy::Competitive,
            roundMoney(price),
            product.currency,
            {
                {"competitor_median", median},
                {"adjustment_percent", adjustmentPercent},
                {"competitor_min", prices.front()},
                {"competitor_max", prices.back()}
            }
        };
    }

    PricingResult freemium(
        const Product& product,
        double premiumPrice,
        int freeLimit,
        int premiumLimit
    ) const {
        requireFiniteNonNegative(premiumPrice, "Premium price");

        if (premiumPrice == 0 ||
            freeLimit < 0 ||
            premiumLimit <= freeLimit) {
            throw std::invalid_argument("Invalid freemium configuration");
        }

        return {
            product.id,
            Strategy::Freemium,
            roundMoney(premiumPrice),
            product.currency,
            {
                {"free_tier_price", 0},
                {"free_usage_limit", static_cast<double>(freeLimit)},
                {"premium_usage_limit", static_cast<double>(premiumLimit)}
            }
        };
    }

    PricingResult subscription(
        const Product& product,
        double monthlyPrice,
        BillingPeriod period,
        double annualDiscountPercent = 0
    ) const {
        requireFiniteNonNegative(monthlyPrice, "Monthly price");

        if (monthlyPrice == 0 ||
            !std::isfinite(annualDiscountPercent) ||
            annualDiscountPercent < 0 ||
            annualDiscountPercent >= 100) {
            throw std::invalid_argument("Invalid subscription parameters");
        }

        double price = monthlyPrice;
        if (period == BillingPeriod::Annual) {
            price = monthlyPrice * 12 *
                    (1 - annualDiscountPercent / 100);
        }

        return {
            product.id,
            Strategy::Subscription,
            roundMoney(price),
            product.currency,
            {
                {"monthly_equivalent",
                    period == BillingPeriod::Annual ? price / 12 : price},
                {"annual_discount_percent",
                    period == BillingPeriod::Annual
                        ? annualDiscountPercent : 0}
            }
        };
    }

    PricingResult usageBased(
        const Product& product,
        long long units,
        double rate,
        long long includedUnits,
        double minimumCharge
    ) const {
        requireFiniteNonNegative(rate, "Usage rate");
        requireFiniteNonNegative(minimumCharge, "Minimum charge");

        if (units < 0 || includedUnits < 0) {
            throw std::invalid_argument("Usage cannot be negative");
        }

        long long billable = std::max(0LL, units - includedUnits);
        double variableCharge = static_cast<double>(billable) * rate;
        double price = std::max(variableCharge, minimumCharge);

        return {
            product.id,
            Strategy::UsageBased,
            roundMoney(price),
            product.currency,
            {
                {"total_units", static_cast<double>(units)},
                {"included_units", static_cast<double>(includedUnits)},
                {"billable_units", static_cast<double>(billable)},
                {"rate", rate},
                {"variable_charge", variableCharge},
                {"minimum_charge", minimumCharge}
            }
        };
    }
};

struct RepositoryPolicy {
    double minimumGrossMarginPercent = 0;
    double maximumValueCapturePercent = 100;
    double maximumCompetitiveAdjustmentPercent = 100;

    bool validate(const PricingResult& result, const Product& product) const {
        if (result.price < 0 || !std::isfinite(result.price)) {
            return false;
        }

        if (result.strategy == Strategy::CostPlus && result.price > 0) {
            double margin =
                (result.price - product.unitCost) / result.price * 100;

            if (margin < minimumGrossMarginPercent) {
                return false;
            }
        }

        if (result.strategy == Strategy::ValueBased) {
            auto it = result.metrics.find("capture_percent");
            if (it == result.metrics.end() ||
                it->second > maximumValueCapturePercent) {
                return false;
            }
        }

        if (result.strategy == Strategy::Competitive) {
            auto it = result.metrics.find("adjustment_percent");
            if (it == result.metrics.end() ||
                std::abs(it->second) > maximumCompetitiveAdjustmentPercent) {
                return false;
            }
        }

        return true;
    }
};

class PricingRepository {
private:
    std::map<std::pair<std::string, Strategy>, PricingResult> records;

public:
    void publish(
        const PricingResult& result,
        const Product& product,
        const RepositoryPolicy& policy
    ) {
        if (!policy.validate(result, product)) {
            throw std::runtime_error("Repository pricing policy rejected the price");
        }

        records[{result.productId, result.strategy}] = result;
    }

    std::optional<PricingResult> find(
        const std::string& productId,
        Strategy strategy
    ) const {
        auto it = records.find({productId, strategy});
        if (it == records.end()) return std::nullopt;
        return it->second;
    }

    void report() const {
        for (const auto& [key, result] : records) {
            std::cout << result.productId << " | "
                      << strategyName(result.strategy) << " | "
                      << result.currency << " "
                      << result.price << '\n';
        }
    }
};

struct DemandResult {
    long long customers;
    double revenue;
    double variableExpense;
    double profit;
    std::optional<long long> breakEvenCustomers;
};

DemandResult evaluateDemand(
    long long potentialCustomers,
    double conversionRate,
    double price,
    double variableCost,
    double fixedCost
) {
    if (potentialCustomers < 0 ||
        !std::isfinite(conversionRate) ||
        conversionRate < 0 || conversionRate > 1) {
        throw std::invalid_argument("Invalid demand assumptions");
    }

    requireFiniteNonNegative(price, "Price");
    requireFiniteNonNegative(variableCost, "Variable cost");
    requireFiniteNonNegative(fixedCost, "Fixed cost");

    long long customers = static_cast<long long>(
        std::floor(potentialCustomers * conversionRate)
    );

    double revenue = customers * price;
    double variableExpense = customers * variableCost;
    double contribution = price - variableCost;

    std::optional<long long> breakEven;
    if (contribution > 0) {
        breakEven = static_cast<long long>(
            std::ceil(fixedCost / contribution)
        );
    }

    return {
        customers,
        roundMoney(revenue),
        roundMoney(variableExpense),
        roundMoney(revenue - variableExpense - fixedCost),
        breakEven
    };
}

void printResult(const PricingResult& result) {
    std::cout << std::left << std::setw(15)
              << strategyName(result.strategy)
              << std::right << result.currency << " "
              << result.price << '\n';
}

int main() {
    try {
        std::cout << std::fixed << std::setprecision(2);

        Product product{
            "SAAS-001",
            "Business Intelligence Platform",
            450,
            5000,
            {999, 1299, 1499, 1799},
            "INR"
        };

        product.validate();

        PricingEngine engine;
        RepositoryPolicy policy;
        policy.minimumGrossMarginPercent = 10;
        policy.maximumValueCapturePercent = 50;
        policy.maximumCompetitiveAdjustmentPercent = 30;

        PricingRepository repository;

        std::vector<PricingResult> results{
            engine.costPlus(product, 50),
            engine.valueBased(product, 25),
            engine.competitive(product, -5),
            engine.freemium(product, 999, 100, 5000),
            engine.subscription(
                product, 1200, BillingPeriod::Annual, 15
            ),
            engine.usageBased(product, 2500, 0.8, 500, 100)
        };

        std::cout << "PRICING STRATEGY EVALUATION\n";

        for (const auto& result : results) {
            repository.publish(result, product, policy);
            printResult(result);
        }

        std::cout << "\nDEMAND AND PROFITABILITY\n";

        DemandResult demand = evaluateDemand(
            10000, 0.08, 1200, 350, 250000
        );

        std::cout << "Customers: " << demand.customers << '\n';
        std::cout << "Revenue: " << demand.revenue << '\n';
        std::cout << "Variable expense: " << demand.variableExpense << '\n';
        std::cout << "Profit: " << demand.profit << '\n';

        if (demand.breakEvenCustomers) {
            std::cout << "Break-even customers: "
                      << *demand.breakEvenCustomers << '\n';
        } else {
            std::cout << "Break-even cannot be reached at this contribution.\n";
        }

        std::cout << "\nREPOSITORY REPORT\n";
        repository.report();

        auto stored = repository.find(
            "SAAS-001", Strategy::Subscription
        );

        if (stored) {
            std::cout << "\nSubscription record verified.\n";
        }

        try {
            engine.usageBased(product, -10, 2, 0, 0);
        } catch (const std::invalid_argument& error) {
            std::cout << "\nExpected validation failure: "
                      << error.what() << '\n';
        }

    } catch (const std::exception& error) {
        std::cerr << "Application error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
