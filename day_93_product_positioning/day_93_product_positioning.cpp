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

enum class MarketPosition {
    Leader,
    Challenger,
    Follower
};

enum class Strategy {
    CostLeadership,
    Differentiation,
    Focus,
    Premium,
    Balanced
};

struct Product {
    string id;
    string name;
    string company;
    string category;
    double price;
    double quality;
    double innovation;
    double reliability;
    double support;
    set<string> features;
};

struct CustomerSegment {
    string name;
    double priceSensitivity;
    double qualityImportance;
    double innovationImportance;
};

struct Weights {
    double price = 1.0;
    double quality = 1.0;
    double innovation = 1.0;
    double reliability = 1.0;
    double support = 0.8;
};

struct Differentiation {
    double price = 0;
    double quality = 0;
    double innovation = 0;
    double reliability = 0;
    double support = 0;
};

struct Evaluation {
    string productId;
    double score;
    double competitorAverage;
    MarketPosition position;
    Strategy strategy;
    Differentiation differences;
    vector<string> advantages;
    vector<string> gaps;
};

class PositioningException : public runtime_error {
public:
    explicit PositioningException(const string& message)
        : runtime_error(message) {}
};

class RepositoryGovernanceEngine {
private:
    map<string, Product> products;
    map<string, CustomerSegment> segments;
    Weights weights;
    double differentiationThreshold = 1.5;

    static void validateText(const string& value, const string& field) {
        if (value.empty()) {
            throw PositioningException(field + " cannot be empty.");
        }
    }

    static void validateRating(double value, const string& field) {
        if (!isfinite(value) || value < 0 || value > 10) {
            throw PositioningException(field + " must be between 0 and 10.");
        }
    }

    static void validateProduct(const Product& product) {
        validateText(product.id, "Product ID");
        validateText(product.name, "Product name");
        validateText(product.company, "Company");
        validateText(product.category, "Category");

        if (!isfinite(product.price) || product.price <= 0) {
            throw PositioningException("Product price must be positive.");
        }

        validateRating(product.quality, "Quality");
        validateRating(product.innovation, "Innovation");
        validateRating(product.reliability, "Reliability");
        validateRating(product.support, "Customer support");
    }

    static double affordability(double price, double maximumPrice) {
        if (maximumPrice <= 0) {
            throw PositioningException("Maximum price must be positive.");
        }

        return 10.0 * (1.0 - price / maximumPrice);
    }

    static double mean(const vector<double>& values) {
        if (values.empty()) {
            throw PositioningException("Cannot calculate an empty average.");
        }

        return accumulate(values.begin(), values.end(), 0.0)
               / static_cast<double>(values.size());
    }

    vector<double> attributes(
        const Product& product,
        double maximumPrice
    ) const {
        return {
            affordability(product.price, maximumPrice),
            product.quality,
            product.innovation,
            product.reliability,
            product.support
        };
    }

    double calculateScore(
        const Product& product,
        const CustomerSegment& segment,
        double maximumPrice
    ) const {
        const vector<double> attributeValues =
            attributes(product, maximumPrice);

        const vector<double> rawWeights = {
            weights.price * segment.priceSensitivity,
            weights.quality * segment.qualityImportance,
            weights.innovation * segment.innovationImportance,
            weights.reliability * segment.qualityImportance,
            weights.support * segment.qualityImportance
        };

        const double total = accumulate(
            rawWeights.begin(),
            rawWeights.end(),
            0.0
        );

        if (total <= 0) {
            throw PositioningException(
                "Customer preferences cannot all be zero."
            );
        }

        double score = 0;

        for (size_t i = 0; i < attributeValues.size(); ++i) {
            score += attributeValues[i] * rawWeights[i] / total;
        }

        return score;
    }

    Differentiation calculateDifferences(
        const Product& target,
        const vector<Product>& competitors,
        double maximumPrice
    ) const {
        vector<double> averages(5, 0.0);

        for (const Product& competitor : competitors) {
            vector<double> values = attributes(competitor, maximumPrice);

            for (size_t i = 0; i < values.size(); ++i) {
                averages[i] += values[i];
            }
        }

        for (double& value : averages) {
            value /= static_cast<double>(competitors.size());
        }

        const vector<double> targetValues =
            attributes(target, maximumPrice);

        return {
            targetValues[0] - averages[0],
            targetValues[1] - averages[1],
            targetValues[2] - averages[2],
            targetValues[3] - averages[3],
            targetValues[4] - averages[4]
        };
    }

    void classifyDifferentiation(
        const Differentiation& differences,
        vector<string>& advantages,
        vector<string>& gaps
    ) const {
        const vector<pair<string, double>> values = {
            {"Price affordability", differences.price},
            {"Quality", differences.quality},
            {"Innovation", differences.innovation},
            {"Reliability", differences.reliability},
            {"Customer support", differences.support}
        };

        for (const auto& item : values) {
            if (item.second >= differentiationThreshold) {
                advantages.push_back(item.first);
            } else if (item.second <= -differentiationThreshold) {
                gaps.push_back(item.first);
            }
        }
    }

public:
    explicit RepositoryGovernanceEngine(
        const Weights& configuredWeights = Weights()
    ) : weights(configuredWeights) {
        const double total =
            weights.price +
            weights.quality +
            weights.innovation +
            weights.reliability +
            weights.support;

        if (total <= 0) {
            throw PositioningException("At least one weight must be positive.");
        }

        const vector<double> values = {
            weights.price,
            weights.quality,
            weights.innovation,
            weights.reliability,
            weights.support
        };

        for (double value : values) {
            if (!isfinite(value) || value < 0) {
                throw PositioningException("Invalid evaluation weight.");
            }
        }
    }

    void addProduct(const Product& product) {
        validateProduct(product);

        if (products.find(product.id) != products.end()) {
            throw PositioningException("Duplicate product ID.");
        }

        products.emplace(product.id, product);
    }

    void addSegment(const CustomerSegment& segment) {
        validateText(segment.name, "Segment name");

        validateRating(segment.priceSensitivity, "Price sensitivity");
        validateRating(segment.qualityImportance, "Quality importance");
        validateRating(segment.innovationImportance, "Innovation importance");

        if (segment.priceSensitivity +
            segment.qualityImportance +
            segment.innovationImportance == 0) {
            throw PositioningException("Segment preferences cannot be zero.");
        }

        if (segments.find(segment.name) != segments.end()) {
            throw PositioningException("Duplicate customer segment.");
        }

        segments.emplace(segment.name, segment);
    }

    Evaluation evaluate(
        const string& productId,
        const vector<string>& competitorIds,
        const string& segmentName
    ) const {
        auto targetIterator = products.find(productId);
        auto segmentIterator = segments.find(segmentName);

        if (targetIterator == products.end()) {
            throw PositioningException("Target product not found.");
        }

        if (segmentIterator == segments.end()) {
            throw PositioningException("Customer segment not found.");
        }

        if (competitorIds.empty()) {
            throw PositioningException("At least one competitor is required.");
        }

        set<string> uniqueIds;

        vector<Product> competitors;
        double maximumPrice = targetIterator->second.price;

        for (const string& id : competitorIds) {
            if (!uniqueIds.insert(id).second) {
                throw PositioningException("Duplicate competitor ID.");
            }

            if (id == productId) {
                throw PositioningException("Self-comparison is not allowed.");
            }

            auto iterator = products.find(id);

            if (iterator == products.end()) {
                throw PositioningException("Competitor product not found.");
            }

            if (iterator->second.category != targetIterator->second.category) {
                throw PositioningException("Products must share a category.");
            }

            competitors.push_back(iterator->second);
            maximumPrice = max(maximumPrice, iterator->second.price);
        }

        const Product& target = targetIterator->second;
        const CustomerSegment& segment = segmentIterator->second;

        const double targetScore =
            calculateScore(target, segment, maximumPrice);

        vector<double> competitorScores;

        for (const Product& competitor : competitors) {
            competitorScores.push_back(
                calculateScore(competitor, segment, maximumPrice)
            );
        }

        const double competitorAverage = mean(competitorScores);
        const double highestCompetitor =
            *max_element(competitorScores.begin(), competitorScores.end());

        MarketPosition position;

        if (targetScore >= highestCompetitor) {
            position = MarketPosition::Leader;
        } else if (targetScore > competitorAverage) {
            position = MarketPosition::Challenger;
        } else {
            position = MarketPosition::Follower;
        }

        Differentiation differences = calculateDifferences(
            target,
            competitors,
            maximumPrice
        );

        Strategy strategy = Strategy::Balanced;

        if (differences.price >= 2.0) {
            strategy = Strategy::CostLeadership;
        } else if (differences.quality >= 2.0 ||
                   differences.innovation >= 2.0) {
            strategy = Strategy::Differentiation;
        } else if (targetScore >= 8.0) {
            strategy = Strategy::Premium;
        } else if (
            differences.reliability >= differentiationThreshold ||
            differences.support >= differentiationThreshold
        ) {
            strategy = Strategy::Focus;
        }

        vector<string> advantages;
        vector<string> gaps;

        classifyDifferentiation(
            differences,
            advantages,
            gaps
        );

        return {
            productId,
            targetScore,
            competitorAverage,
            position,
            strategy,
            differences,
            advantages,
            gaps
        };
    }

    static string toString(MarketPosition position) {
        switch (position) {
            case MarketPosition::Leader: return "Leader";
            case MarketPosition::Challenger: return "Challenger";
            case MarketPosition::Follower: return "Follower";
        }

        return "Unknown";
    }

    static string toString(Strategy strategy) {
        switch (strategy) {
            case Strategy::CostLeadership: return "Cost Leadership";
            case Strategy::Differentiation: return "Differentiation";
            case Strategy::Focus: return "Focus";
            case Strategy::Premium: return "Premium";
            case Strategy::Balanced: return "Balanced";
        }

        return "Unknown";
    }

    void printEvaluation(const Evaluation& result) const {
        cout << "\nProduct: " << result.productId << '\n';

        cout << "Weighted score: "
             << fixed << setprecision(2)
             << result.score << "/10\n";

        cout << "Competitor average: "
             << result.competitorAverage << "/10\n";

        cout << "Market position: "
             << toString(result.position) << '\n';

        cout << "Strategy: "
             << toString(result.strategy) << '\n';

        cout << "Differentiation:\n";

        cout << "  Price affordability: "
             << result.differences.price << '\n';

        cout << "  Quality: "
             << result.differences.quality << '\n';

        cout << "  Innovation: "
             << result.differences.innovation << '\n';

        cout << "  Reliability: "
             << result.differences.reliability << '\n';

        cout << "  Support: "
             << result.differences.support << '\n';

        cout << "Advantages: ";

        for (const string& item : result.advantages) {
            cout << item << "; ";
        }

        cout << "\nGaps: ";

        for (const string& item : result.gaps) {
            cout << item << "; ";
        }

        cout << '\n';
    }
};

int main() {
    try {
        RepositoryGovernanceEngine engine;

        engine.addSegment({
            "Enterprise Buyers",
            4.0,
            9.0,
            8.0
        });

        engine.addProduct({
            "P001",
            "Nexus Enterprise",
            "Nexus Systems",
            "Enterprise Software",
            1200,
            9.2,
            9.0,
            9.5,
            9.0,
            {"security", "automation", "analytics"}
        });

        engine.addProduct({
            "P002",
            "Core Business Suite",
            "Core Technologies",
            "Enterprise Software",
            950,
            8.0,
            7.0,
            8.2,
            7.5,
            {"analytics", "reporting"}
        });

        engine.addProduct({
            "P003",
            "Velocity Platform",
            "Velocity Labs",
            "Enterprise Software",
            1500,
            8.7,
            9.5,
            8.5,
            8.0,
            {"automation", "integration", "security"}
        });

        cout << "PRODUCT POSITIONING ENGINE\n";
        cout << "==========================\n";

        const vector<string> products = {"P001", "P002", "P003"};

        for (const string& id : products) {
            vector<string> competitors;

            for (const string& other : products) {
                if (id != other) {
                    competitors.push_back(other);
                }
            }

            Evaluation result = engine.evaluate(
                id,
                competitors,
                "Enterprise Buyers"
            );

            engine.printEvaluation(result);
        }

        // Demonstrate invalid price handling.
        try {
            engine.addProduct({
                "P004",
                "Invalid Product",
                "Example Company",
                "Enterprise Software",
                -500,
                8,
                8,
                8,
                8,
                {}
            });
        } catch (const PositioningException& error) {
            cout << "\nValidation successful: "
                 << error.what() << '\n';
        }

        // Demonstrate missing competitor handling.
        try {
            engine.evaluate(
                "P001",
                {"UNKNOWN"},
                "Enterprise Buyers"
            );
        } catch (const PositioningException& error) {
            cout << "Failure handling successful: "
                 << error.what() << '\n';
        }

    } catch (const exception& error) {
        cerr << "System error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
