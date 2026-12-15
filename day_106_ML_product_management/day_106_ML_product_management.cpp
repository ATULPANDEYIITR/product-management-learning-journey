/*
 * ML Product Management Lifecycle
 * Training, validation, inference, deployment, and monitoring.
 *
 * Compile:
 * g++ -std=c++17 -O2 -Wall -Wextra ml_product_management.cpp -o ml_product_management
 *
 * Run:
 * ./ml_product_management
 */

#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

struct Sample {
    int id;
    vector<double> features;
    int label;
};

struct Metrics {
    double accuracy;
    double precision;
    double recall;
    double f1;

    int tp;
    int tn;
    int fp;
    int fn;
};

class MLProductManager {
private:
    double learningRate;
    int epochs;
    double deploymentThreshold;

    vector<double> weights;
    double bias = 0.0;

    bool trained = false;
    bool deployed = false;

    double trainingLoss = 0.0;
    Metrics validationMetrics{};

    const string version = "1.0.0";

    static double sigmoid(double value) {
        if (value >= 0.0) {
            return 1.0 / (1.0 + exp(-min(value, 700.0)));
        }

        double exponential = exp(max(value, -700.0));
        return exponential / (1.0 + exponential);
    }

    static void validateFeatures(const vector<double>& features) {
        if (features.size() != 2) {
            throw invalid_argument("Exactly two features are required.");
        }

        for (double value : features) {
            if (!isfinite(value)) {
                throw invalid_argument("Features must be finite.");
            }
        }
    }

    static void validateData(const vector<Sample>& data) {
        if (data.empty()) {
            throw invalid_argument("Dataset cannot be empty.");
        }

        set<int> identifiers;

        for (const auto& sample : data) {
            if (!identifiers.insert(sample.id).second) {
                throw invalid_argument("Duplicate sample identifier.");
            }

            validateFeatures(sample.features);

            if (sample.label != 0 && sample.label != 1) {
                throw invalid_argument("Labels must be binary.");
            }
        }
    }

public:
    MLProductManager(
        double lr = 0.5,
        int epochCount = 500,
        double threshold = 0.80
    ) : learningRate(lr),
        epochs(epochCount),
        deploymentThreshold(threshold),
        weights(2, 0.0) {

        if (!isfinite(lr) || lr <= 0 || lr > 1) {
            throw invalid_argument("Invalid learning rate.");
        }

        if (epochCount <= 0 || epochCount > 100000) {
            throw invalid_argument("Invalid epoch count.");
        }

        if (!isfinite(threshold) || threshold < 0 || threshold > 1) {
            throw invalid_argument("Invalid deployment threshold.");
        }
    }

    static vector<Sample> generateData(int start, int end) {
        if (start < 0 || end <= start) {
            throw invalid_argument("Invalid dataset range.");
        }

        vector<Sample> data;

        for (int i = start; i < end; ++i) {
            double x1 = (i % 10) / 10.0;
            double x2 = ((i * 7) % 11) / 10.0;

            int label = (1.4 * x1 + 0.9 * x2 > 1.0) ? 1 : 0;

            data.push_back({
                i,
                {x1, x2},
                label
            });
        }

        return data;
    }

    double predictProbability(const vector<double>& features) const {
        if (!trained) {
            throw runtime_error("Model has not been trained.");
        }

        validateFeatures(features);

        double score = bias;

        for (size_t i = 0; i < weights.size(); ++i) {
            score += weights[i] * features[i];
        }

        return sigmoid(score);
    }

    int predict(const vector<double>& features) const {
        return predictProbability(features) >= 0.5 ? 1 : 0;
    }

    void train(const vector<Sample>& data) {
        validateData(data);

        weights.assign(2, 0.0);
        bias = 0.0;

        const double count = static_cast<double>(data.size());

        for (int epoch = 0; epoch < epochs; ++epoch) {
            vector<double> gradients(2, 0.0);
            double biasGradient = 0.0;

            for (const auto& sample : data) {
                double score = bias;

                for (size_t j = 0; j < 2; ++j) {
                    score += weights[j] * sample.features[j];
                }

                double error = sigmoid(score) - sample.label;

                for (size_t j = 0; j < 2; ++j) {
                    gradients[j] += error * sample.features[j];
                }

                biasGradient += error;
            }

            for (size_t j = 0; j < 2; ++j) {
                weights[j] -= learningRate * gradients[j] / count;
            }

            bias -= learningRate * biasGradient / count;
        }

        trained = true;
        trainingLoss = calculateLoss(data);
    }

    double calculateLoss(const vector<Sample>& data) const {
        if (!trained) {
            throw runtime_error("Model has not been trained.");
        }

        const double epsilon = 1e-12;
        double totalLoss = 0.0;

        for (const auto& sample : data) {
            double probability = predictProbability(sample.features);

            probability = clamp(
                probability,
                epsilon,
                1.0 - epsilon
            );

            totalLoss -=
                sample.label * log(probability) +
                (1 - sample.label) * log(1.0 - probability);
        }

        return totalLoss / data.size();
    }

    Metrics evaluate(const vector<Sample>& data) const {
        validateData(data);

        Metrics result{};

        for (const auto& sample : data) {
            int prediction = predict(sample.features);

            if (prediction == 1 && sample.label == 1) {
                ++result.tp;
            } else if (prediction == 0 && sample.label == 0) {
                ++result.tn;
            } else if (prediction == 1 && sample.label == 0) {
                ++result.fp;
            } else {
                ++result.fn;
            }
        }

        result.accuracy =
            static_cast<double>(result.tp + result.tn) / data.size();

        result.precision = result.tp + result.fp
            ? static_cast<double>(result.tp) / (result.tp + result.fp)
            : 0.0;

        result.recall = result.tp + result.fn
            ? static_cast<double>(result.tp) / (result.tp + result.fn)
            : 0.0;

        result.f1 = result.precision + result.recall
            ? 2.0 * result.precision * result.recall /
              (result.precision + result.recall)
            : 0.0;

        return result;
    }

    bool deploy(const Metrics& metrics) {
        if (!trained) {
            throw runtime_error("Cannot deploy an untrained model.");
        }

        validationMetrics = metrics;

        deployed =
            metrics.accuracy >= deploymentThreshold &&
            metrics.f1 >= deploymentThreshold;

        return deployed;
    }

    void inference(const vector<double>& features) const {
        if (!deployed) {
            throw runtime_error("Model is not deployed.");
        }

        double probability = predictProbability(features);

        cout << "Prediction: "
             << (probability >= 0.5 ? 1 : 0) << '\n';

        cout << "Probability: "
             << probability << '\n';

        cout << "Model version: " << version << '\n';
    }

    void monitor(const vector<Sample>& data) const {
        if (!deployed) {
            throw runtime_error("Monitoring requires deployment.");
        }

        Metrics metrics = evaluate(data);
        double loss = calculateLoss(data);

        bool warning =
            metrics.accuracy < deploymentThreshold ||
            metrics.f1 < deploymentThreshold;

        cout << fixed << setprecision(4);

        cout << "Accuracy: " << metrics.accuracy << '\n';
        cout << "Precision: " << metrics.precision << '\n';
        cout << "Recall: " << metrics.recall << '\n';
        cout << "F1 Score: " << metrics.f1 << '\n';
        cout << "Log Loss: " << loss << '\n';

        cout << "Monitoring Status: "
             << (warning ? "WARNING" : "HEALTHY") << '\n';

        if (metrics.accuracy < deploymentThreshold) {
            cout << "ALERT: Accuracy below threshold.\n";
        }

        if (metrics.f1 < deploymentThreshold) {
            cout << "ALERT: F1 score below threshold.\n";
        }
    }

    void report() const {
        cout << "\nModel Version: " << version << '\n';
        cout << "Weights: ";

        for (double weight : weights) {
            cout << weight << " ";
        }

        cout << "\nBias: " << bias << '\n';
        cout << "Training Loss: " << trainingLoss << '\n';
        cout << "Deployment: "
             << (deployed ? "APPROVED" : "NOT DEPLOYED")
             << '\n';
    }
};

int main() {
    try {
        MLProductManager manager;

        auto training = MLProductManager::generateData(0, 30);
        auto validation = MLProductManager::generateData(30, 40);
        auto monitoring = MLProductManager::generateData(40, 50);

        cout << fixed << setprecision(6);

        cout << "\n=== ML PRODUCT MANAGEMENT ===\n";

        cout << "\n1. Training\n";
        manager.train(training);

        cout << "\n2. Validation\n";
        Metrics metrics = manager.evaluate(validation);

        cout << "Accuracy: " << metrics.accuracy << '\n';
        cout << "Precision: " << metrics.precision << '\n';
        cout << "Recall: " << metrics.recall << '\n';
        cout << "F1 Score: " << metrics.f1 << '\n';

        cout << "\n3. Deployment\n";

        if (!manager.deploy(metrics)) {
            cout << "Deployment REJECTED\n";
            return 0;
        }

        cout << "Deployment APPROVED\n";

        cout << "\n4. Inference\n";
        manager.inference({0.8, 0.7});

        cout << "\n5. Production Monitoring\n";
        manager.monitor(monitoring);

        cout << "\n6. Model Report\n";
        manager.report();

    } catch (const exception& error) {
        cerr << "ERROR: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
