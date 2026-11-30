#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <random>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

class StatisticalException : public runtime_error {
public:
    explicit StatisticalException(const string& message)
        : runtime_error(message) {}
};

struct DescriptiveStatistics {
    size_t count;
    double mean;
    double median;
    double minimum;
    double maximum;
    double range;
    double populationVariance;
    double sampleVariance;
    double populationStdDev;
    double sampleStdDev;
    double q1;
    double q3;
    double iqr;
    double coefficientOfVariation;
};

struct CorrelationResult {
    double coefficient;
    double covariance;
    string strength;
    string direction;
};

struct ConfidenceInterval {
    double estimate;
    double lower;
    double upper;
    double confidenceLevel;
    string method;
};

enum class Distribution {
    Normal,
    Uniform,
    Bernoulli,
    Exponential
};

class StatisticalEngine {
private:
    static void validate(
        const vector<double>& data,
        size_t minimum = 1
    ) {
        if (data.size() < minimum) {
            throw StatisticalException(
                "Insufficient observations."
            );
        }

        for (double value : data) {
            if (!isfinite(value)) {
                throw StatisticalException(
                    "Dataset contains a non-finite value."
                );
            }
        }
    }

    static double average(const vector<double>& data) {
        validate(data);

        return accumulate(
            data.begin(), data.end(), 0.0
        ) / static_cast<double>(data.size());
    }

public:
    static double quantile(
        vector<double> data,
        double probability
    ) {
        validate(data);

        if (probability < 0 || probability > 1) {
            throw StatisticalException(
                "Quantile probability must be between 0 and 1."
            );
        }

        sort(data.begin(), data.end());

        const double position =
            (data.size() - 1) * probability;

        const size_t lower = static_cast<size_t>(floor(position));
        const size_t upper = static_cast<size_t>(ceil(position));

        if (lower == upper) {
            return data[lower];
        }

        const double fraction = position - lower;

        return data[lower] * (1 - fraction)
            + data[upper] * fraction;
    }

    static double variance(
        const vector<double>& data,
        bool sample = true
    ) {
        validate(data, sample ? 2 : 1);

        const double meanValue = average(data);

        double sum = 0;

        for (double value : data) {
            const double difference = value - meanValue;
            sum += difference * difference;
        }

        const double denominator =
            data.size() - (sample ? 1 : 0);

        return sum / denominator;
    }

    static DescriptiveStatistics describe(
        const vector<double>& data
    ) {
        validate(data);

        vector<double> sorted = data;

        sort(sorted.begin(), sorted.end());

        const double meanValue = average(data);
        const double medianValue = quantile(data, 0.5);
        const double populationVariance = variance(data, false);
        const double sampleVariance = data.size() >= 2
            ? variance(data, true) : 0.0;

        const double q1 = quantile(data, 0.25);
        const double q3 = quantile(data, 0.75);

        return {
            data.size(),
            meanValue,
            medianValue,
            sorted.front(),
            sorted.back(),
            sorted.back() - sorted.front(),
            populationVariance,
            sampleVariance,
            sqrt(populationVariance),
            sqrt(sampleVariance),
            q1,
            q3,
            q3 - q1,
            meanValue == 0
                ? 0
                : sqrt(populationVariance) /
                    abs(meanValue) * 100
        };
    }

    static double covariance(
        const vector<double>& x,
        const vector<double>& y,
        bool sample = true
    ) {
        validate(x, 2);
        validate(y, 2);

        if (x.size() != y.size()) {
            throw StatisticalException(
                "Dataset lengths must match."
            );
        }

        const double meanX = average(x);
        const double meanY = average(y);

        double sum = 0;

        for (size_t i = 0; i < x.size(); i++) {
            sum += (x[i] - meanX) * (y[i] - meanY);
        }

        return sum / (x.size() - (sample ? 1 : 0));
    }

    static CorrelationResult pearson(
        const vector<double>& x,
        const vector<double>& y
    ) {
        validate(x, 2);
        validate(y, 2);

        if (x.size() != y.size()) {
            throw StatisticalException(
                "Dataset lengths must match."
            );
        }

        const double meanX = average(x);
        const double meanY = average(y);

        double numerator = 0;
        double sumX = 0;
        double sumY = 0;

        for (size_t i = 0; i < x.size(); i++) {
            const double dx = x[i] - meanX;
            const double dy = y[i] - meanY;

            numerator += dx * dy;
            sumX += dx * dx;
            sumY += dy * dy;
        }

        if (sumX == 0 || sumY == 0) {
            throw StatisticalException(
                "Correlation is undefined for constant variables."
            );
        }

        const double coefficient =
            numerator / sqrt(sumX * sumY);

        const double magnitude = abs(coefficient);

        string strength =
            magnitude < 0.2 ? "negligible" :
            magnitude < 0.4 ? "weak" :
            magnitude < 0.6 ? "moderate" :
            magnitude < 0.8 ? "strong" : "very strong";

        string direction =
            coefficient > 0 ? "positive" :
            coefficient < 0 ? "negative" : "none";

        return {
            coefficient,
            covariance(x, y),
            strength,
            direction
        };
    }

    static double normalPDF(
        double value,
        double meanValue,
        double stdDev
    ) {
        if (stdDev <= 0 || !isfinite(stdDev)) {
            throw StatisticalException(
                "Standard deviation must be positive."
            );
        }

        const double z = (value - meanValue) / stdDev;

        return exp(-0.5 * z * z) /
            (stdDev * sqrt(2 * acos(-1.0)));
    }

    static double normalCDF(
        double value,
        double meanValue,
        double stdDev
    ) {
        if (stdDev <= 0 || !isfinite(stdDev)) {
            throw StatisticalException(
                "Standard deviation must be positive."
            );
        }

        const double z =
            (value - meanValue) / (stdDev * sqrt(2.0));

        return 0.5 * (1 + erf(z));
    }

    static double zScore(
        double value,
        double meanValue,
        double stdDev
    ) {
        if (stdDev <= 0) {
            throw StatisticalException(
                "Standard deviation must be positive."
            );
        }

        return (value - meanValue) / stdDev;
    }

    static ConfidenceInterval confidenceInterval(
        const vector<double>& data,
        double confidenceLevel = 0.95
    ) {
        validate(data, 2);

        map<double, double> criticalValues = {
            {0.90, 1.644854},
            {0.95, 1.959964},
            {0.98, 2.326348},
            {0.99, 2.575829}
        };

        if (!criticalValues.count(confidenceLevel)) {
            throw StatisticalException(
                "Unsupported confidence level."
            );
        }

        const double estimate = average(data);

        const double standardError =
            sqrt(variance(data, true)) / sqrt(data.size());

        const double margin =
            criticalValues.at(confidenceLevel) * standardError;

        return {
            estimate,
            estimate - margin,
            estimate + margin,
            confidenceLevel,
            "Normal approximation using sample deviation"
        };
    }

    static vector<double> detectOutliers(
        const vector<double>& data
    ) {
        validate(data, 2);

        const double q1 = quantile(data, 0.25);
        const double q3 = quantile(data, 0.75);
        const double iqr = q3 - q1;

        const double lower = q1 - 1.5 * iqr;
        const double upper = q3 + 1.5 * iqr;

        vector<double> outliers;

        copy_if(
            data.begin(),
            data.end(),
            back_inserter(outliers),
            [lower, upper](double value) {
                return value < lower || value > upper;
            }
        );

        return outliers;
    }
};

class DistributionSimulator {
private:
    mt19937 generator;

public:
    explicit DistributionSimulator(unsigned int seed = 42)
        : generator(seed) {}

    vector<double> generate(
        Distribution distribution,
        size_t count,
        double first = 0,
        double second = 1
    ) {
        if (count == 0 || count > 1000000) {
            throw StatisticalException(
                "Invalid sample size."
            );
        }

        vector<double> result;
        result.reserve(count);

        switch (distribution) {
            case Distribution::Normal: {
                if (second <= 0) {
                    throw StatisticalException(
                        "Standard deviation must be positive."
                    );
                }

                normal_distribution<double> dist(first, second);

                for (size_t i = 0; i < count; i++) {
                    result.push_back(dist(generator));
                }

                break;
            }

            case Distribution::Uniform: {
                if (first >= second) {
                    throw StatisticalException(
                        "Invalid uniform boundaries."
                    );
                }

                uniform_real_distribution<double> dist(first, second);

                for (size_t i = 0; i < count; i++) {
                    result.push_back(dist(generator));
                }

                break;
            }

            case Distribution::Bernoulli: {
                if (first < 0 || first > 1) {
                    throw StatisticalException(
                        "Probability must be between 0 and 1."
                    );
                }

                bernoulli_distribution dist(first);

                for (size_t i = 0; i < count; i++) {
                    result.push_back(
                        static_cast<double>(dist(generator))
                    );
                }

                break;
            }

            case Distribution::Exponential: {
                if (first <= 0) {
                    throw StatisticalException(
                        "Rate must be positive."
                    );
                }

                exponential_distribution<double> dist(first);

                for (size_t i = 0; i < count; i++) {
                    result.push_back(dist(generator));
                }

                break;
            }
        }

        return result;
    }
};

class StatisticalReport {
public:
    static void print(
        const DescriptiveStatistics& stats
    ) {
        cout << fixed << setprecision(4);

        cout << "\nDESCRIPTIVE STATISTICS\n";
        cout << "Observations: " << stats.count << '\n';
        cout << "Mean: " << stats.mean << '\n';
        cout << "Median: " << stats.median << '\n';
        cout << "Minimum: " << stats.minimum << '\n';
        cout << "Maximum: " << stats.maximum << '\n';
        cout << "Range: " << stats.range << '\n';
        cout << "Population variance: "
             << stats.populationVariance << '\n';
        cout << "Sample variance: "
             << stats.sampleVariance << '\n';
        cout << "Population standard deviation: "
             << stats.populationStdDev << '\n';
        cout << "Sample standard deviation: "
             << stats.sampleStdDev << '\n';
        cout << "Q1: " << stats.q1 << '\n';
        cout << "Q3: " << stats.q3 << '\n';
        cout << "IQR: " << stats.iqr << '\n';
        cout << "Coefficient of variation: "
             << stats.coefficientOfVariation << "%\n";
    }

    static void print(
        const CorrelationResult& result
    ) {
        cout << "\nCORRELATION ANALYSIS\n";
        cout << "Pearson coefficient: "
             << result.coefficient << '\n';
        cout << "Covariance: "
             << result.covariance << '\n';
        cout << "Strength: "
             << result.strength << '\n';
        cout << "Direction: "
             << result.direction << '\n';
    }

    static void print(
        const ConfidenceInterval& interval
    ) {
        cout << "\nCONFIDENCE INTERVAL\n";
        cout << "Estimate: " << interval.estimate << '\n';
        cout << "Lower: " << interval.lower << '\n';
        cout << "Upper: " << interval.upper << '\n';
        cout << "Confidence: "
             << interval.confidenceLevel * 100 << "%\n";
        cout << "Method: " << interval.method << '\n';
    }
};

void runTests() {
    const vector<double> values = {1, 2, 3, 4, 5};

    if (abs(StatisticalEngine::quantile(values, 0.5) - 3) > 1e-9) {
        throw StatisticalException("Median test failed.");
    }

    if (abs(StatisticalEngine::variance(values, false) - 2) > 1e-9) {
        throw StatisticalException("Variance test failed.");
    }

    const auto correlation = StatisticalEngine::pearson(
        {1, 2, 3}, {2, 4, 6}
    );

    if (abs(correlation.coefficient - 1) > 1e-9) {
        throw StatisticalException("Correlation test failed.");
    }

    bool rejected = false;

    try {
        StatisticalEngine::pearson(
            {1, 1, 1}, {2, 3, 4}
        );
    } catch (const StatisticalException&) {
        rejected = true;
    }

    if (!rejected) {
        throw StatisticalException(
            "Constant-variable validation test failed."
        );
    }

    cout << "\nAll statistical tests passed.\n";
}

int main() {
    try {
        const vector<double> transactionValues = {
            120, 135, 142, 128, 150,
            165, 138, 145, 155, 132,
            148, 160, 125, 152, 140,
            175, 130, 145, 158, 138
        };

        const vector<double> advertisingSpend = {
            10, 12, 13, 11, 14,
            16, 12, 13, 15, 11,
            14, 16, 10, 15, 13,
            18, 11, 14, 16, 12
        };

        cout << "STATISTICAL THINKING ENGINE\n";
        cout << "===========================\n";

        const auto stats =
            StatisticalEngine::describe(transactionValues);

        StatisticalReport::print(stats);

        const auto correlation =
            StatisticalEngine::pearson(
                advertisingSpend,
                transactionValues
            );

        StatisticalReport::print(correlation);

        const auto interval =
            StatisticalEngine::confidenceInterval(
                transactionValues, 0.95
            );

        StatisticalReport::print(interval);

        cout << "\nNORMAL DISTRIBUTION\n";

        const double z = StatisticalEngine::zScore(
            160,
            stats.mean,
            stats.populationStdDev
        );

        cout << "Z-score: " << z << '\n';

        cout << "P(X <= 160): "
             << StatisticalEngine::normalCDF(
                    160,
                    stats.mean,
                    stats.populationStdDev
                ) << '\n';

        cout << "Density at 160: "
             << StatisticalEngine::normalPDF(
                    160,
                    stats.mean,
                    stats.populationStdDev
                ) << '\n';

        cout << "\nOUTLIER DETECTION\n";

        vector<double> extended = transactionValues;
        extended.push_back(500);

        const auto outliers =
            StatisticalEngine::detectOutliers(extended);

        for (double value : outliers) {
            cout << "Outlier: " << value << '\n';
        }

        cout << "\nDISTRIBUTION SIMULATION\n";

        DistributionSimulator simulator(42);

        const auto simulated = simulator.generate(
            Distribution::Normal,
            1000,
            100,
            15
        );

        StatisticalReport::print(
            StatisticalEngine::describe(simulated)
        );

        runTests();

    } catch (const exception& error) {
        cerr << "Statistical processing failed: "
             << error.what() << '\n';

        return 1;
    }

    return 0;
}
