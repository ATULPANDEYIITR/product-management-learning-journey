/*
 * ML Product Management Lifecycle
 * Training, validation, inference, deployment, and monitoring.
 *
 * Compile:
 * javac MLProductManagement.java
 *
 * Run:
 * java MLProductManagement
 */

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

public class MLProductManagement {

    static class Sample {
        final int id;
        final double[] features;
        final int label;

        Sample(int id, double[] features, int label) {
            this.id = id;
            this.features = features.clone();
            this.label = label;
        }
    }

    static class Metrics {
        final double accuracy;
        final double precision;
        final double recall;
        final double f1Score;

        final int tp;
        final int tn;
        final int fp;
        final int fn;

        Metrics(
            double accuracy,
            double precision,
            double recall,
            double f1Score,
            int tp,
            int tn,
            int fp,
            int fn
        ) {
            this.accuracy = accuracy;
            this.precision = precision;
            this.recall = recall;
            this.f1Score = f1Score;
            this.tp = tp;
            this.tn = tn;
            this.fp = fp;
            this.fn = fn;
        }
    }

    static class MLProductManager {

        private final double learningRate;
        private final int epochs;
        private final double deploymentThreshold;

        private final double[] weights = {0.0, 0.0};
        private double bias = 0.0;

        private boolean trained = false;
        private boolean deployed = false;

        private double trainingLoss;
        private Metrics validationMetrics;

        private final String version = "1.0.0";

        MLProductManager(
            double learningRate,
            int epochs,
            double deploymentThreshold
        ) {
            if (!Double.isFinite(learningRate) ||
                learningRate <= 0 || learningRate > 1) {
                throw new IllegalArgumentException(
                    "Invalid learning rate."
                );
            }

            if (epochs <= 0 || epochs > 100000) {
                throw new IllegalArgumentException(
                    "Invalid epoch count."
                );
            }

            if (!Double.isFinite(deploymentThreshold) ||
                deploymentThreshold < 0 ||
                deploymentThreshold > 1) {
                throw new IllegalArgumentException(
                    "Invalid deployment threshold."
                );
            }

            this.learningRate = learningRate;
            this.epochs = epochs;
            this.deploymentThreshold = deploymentThreshold;
        }

        static List<Sample> generateData(int start, int end) {
            if (start < 0 || end <= start) {
                throw new IllegalArgumentException(
                    "Invalid dataset range."
                );
            }

            List<Sample> data = new ArrayList<>();

            for (int i = start; i < end; i++) {
                double x1 = (i % 10) / 10.0;
                double x2 = ((i * 7) % 11) / 10.0;

                int label =
                    1.4 * x1 + 0.9 * x2 > 1.0 ? 1 : 0;

                data.add(
                    new Sample(i, new double[]{x1, x2}, label)
                );
            }

            return data;
        }

        private static void validateFeatures(double[] features) {
            if (features == null || features.length != 2) {
                throw new IllegalArgumentException(
                    "Exactly two features are required."
                );
            }

            for (double value : features) {
                if (!Double.isFinite(value)) {
                    throw new IllegalArgumentException(
                        "Features must be finite."
                    );
                }
            }
        }

        private static void validateData(List<Sample> data) {
            if (data == null || data.isEmpty()) {
                throw new IllegalArgumentException(
                    "Dataset cannot be empty."
                );
            }

            Set<Integer> identifiers = new HashSet<>();

            for (Sample sample : data) {
                if (sample == null ||
                    !identifiers.add(sample.id)) {
                    throw new IllegalArgumentException(
                        "Invalid or duplicate sample."
                    );
                }

                validateFeatures(sample.features);

                if (sample.label != 0 && sample.label != 1) {
                    throw new IllegalArgumentException(
                        "Labels must be binary."
                    );
                }
            }
        }

        private static double sigmoid(double value) {
            if (value >= 0) {
                return 1.0 /
                    (1.0 + Math.exp(-Math.min(value, 700.0)));
            }

            double exponential =
                Math.exp(Math.max(value, -700.0));

            return exponential / (1.0 + exponential);
        }

        double predictProbability(double[] features) {
            if (!trained) {
                throw new IllegalStateException(
                    "Model has not been trained."
                );
            }

            validateFeatures(features);

            double score = bias;

            for (int i = 0; i < weights.length; i++) {
                score += weights[i] * features[i];
            }

            return sigmoid(score);
        }

        int predict(double[] features) {
            return predictProbability(features) >= 0.5 ? 1 : 0;
        }

        void train(List<Sample> data) {
            validateData(data);

            weights[0] = 0.0;
            weights[1] = 0.0;
            bias = 0.0;

            int count = data.size();

            for (int epoch = 0; epoch < epochs; epoch++) {
                double[] gradients = {0.0, 0.0};
                double biasGradient = 0.0;

                for (Sample sample : data) {
                    double score =
                        weights[0] * sample.features[0] +
                        weights[1] * sample.features[1] +
                        bias;

                    double error =
                        sigmoid(score) - sample.label;

                    for (int j = 0; j < 2; j++) {
                        gradients[j] +=
                            error * sample.features[j];
                    }

                    biasGradient += error;
                }

                for (int j = 0; j < 2; j++) {
                    weights[j] -=
                        learningRate * gradients[j] / count;
                }

                bias -=
                    learningRate * biasGradient / count;
            }

            trained = true;
            trainingLoss = calculateLoss(data);
        }

        double calculateLoss(List<Sample> data) {
            if (!trained) {
                throw new IllegalStateException(
                    "Model has not been trained."
                );
            }

            double epsilon = 1e-12;
            double totalLoss = 0.0;

            for (Sample sample : data) {
                double probability =
                    predictProbability(sample.features);

                probability = Math.max(
                    epsilon,
                    Math.min(1.0 - epsilon, probability)
                );

                totalLoss -=
                    sample.label * Math.log(probability) +
                    (1 - sample.label) *
                    Math.log(1.0 - probability);
            }

            return totalLoss / data.size();
        }

        Metrics evaluate(List<Sample> data) {
            validateData(data);

            int tp = 0;
            int tn = 0;
            int fp = 0;
            int fn = 0;

            for (Sample sample : data) {
                int prediction = predict(sample.features);

                if (prediction == 1 && sample.label == 1) {
                    tp++;
                } else if (
                    prediction == 0 && sample.label == 0
                ) {
                    tn++;
                } else if (
                    prediction == 1 && sample.label == 0
                ) {
                    fp++;
                } else {
                    fn++;
                }
            }

            double accuracy =
                (double) (tp + tn) / data.size();

            double precision =
                tp + fp == 0 ? 0.0 : (double) tp / (tp + fp);

            double recall =
                tp + fn == 0 ? 0.0 : (double) tp / (tp + fn);

            double f1Score =
                precision + recall == 0
                    ? 0.0
                    : 2.0 * precision * recall /
                      (precision + recall);

            return new Metrics(
                accuracy, precision, recall,
                f1Score, tp, tn, fp, fn
            );
        }

        boolean deploy(Metrics metrics) {
            if (!trained) {
                throw new IllegalStateException(
                    "Cannot deploy an untrained model."
                );
            }

            validationMetrics = metrics;

            deployed =
                metrics.accuracy >= deploymentThreshold &&
                metrics.f1Score >= deploymentThreshold;

            return deployed;
        }

        void inference(double[] features) {
            if (!deployed) {
                throw new IllegalStateException(
                    "Model is not deployed."
                );
            }

            double probability =
                predictProbability(features);

            System.out.println(
                "Prediction: " +
                (probability >= 0.5 ? 1 : 0)
            );

            System.out.println(
                "Probability: " + probability
            );

            System.out.println(
                "Model Version: " + version
            );
        }

        void monitor(List<Sample> data) {
            if (!deployed) {
                throw new IllegalStateException(
                    "Monitoring requires deployment."
                );
            }

            Metrics metrics = evaluate(data);
            double loss = calculateLoss(data);

            boolean warning =
                metrics.accuracy < deploymentThreshold ||
                metrics.f1Score < deploymentThreshold;

            System.out.printf(
                "Accuracy: %.4f%n", metrics.accuracy
            );

            System.out.printf(
                "Precision: %.4f%n", metrics.precision
            );

            System.out.printf(
                "Recall: %.4f%n", metrics.recall
            );

            System.out.printf(
                "F1 Score: %.4f%n", metrics.f1Score
            );

            System.out.printf(
                "Log Loss: %.6f%n", loss
            );

            System.out.println(
                "Monitoring Status: " +
                (warning ? "WARNING" : "HEALTHY")
            );

            if (metrics.accuracy < deploymentThreshold) {
                System.out.println(
                    "ALERT: Accuracy below threshold."
                );
            }

            if (metrics.f1Score < deploymentThreshold) {
                System.out.println(
                    "ALERT: F1 score below threshold."
                );
            }
        }

        void report() {
            System.out.println("Model Version: " + version);
            System.out.println(
                "Weights: " + weights[0] + ", " + weights[1]
            );
            System.out.println("Bias: " + bias);
            System.out.println("Training Loss: " + trainingLoss);
            System.out.println(
                "Deployment: " +
                (deployed ? "APPROVED" : "NOT DEPLOYED")
            );

            if (validationMetrics != null) {
                System.out.println(
                    "Validation Accuracy: " +
                    validationMetrics.accuracy
                );
            }
        }
    }

    public static void main(String[] args) {
        try {
            MLProductManager manager =
                new MLProductManager(0.5, 500, 0.80);

            List<Sample> training =
                MLProductManager.generateData(0, 30);

            List<Sample> validation =
                MLProductManager.generateData(30, 40);

            List<Sample> monitoring =
                MLProductManager.generateData(40, 50);

            System.out.println(
                "\n=== ML PRODUCT MANAGEMENT ==="
            );

            System.out.println("\n1. Training");
            manager.train(training);

            System.out.println(
                "Training Loss: " + manager.trainingLoss
            );

            System.out.println("\n2. Validation");
            Metrics metrics = manager.evaluate(validation);

            System.out.println(
                "Accuracy: " + metrics.accuracy
            );

            System.out.println(
                "Precision: " + metrics.precision
            );

            System.out.println(
                "Recall: " + metrics.recall
            );

            System.out.println(
                "F1 Score: " + metrics.f1Score
            );

            System.out.println("\n3. Deployment");

            if (!manager.deploy(metrics)) {
                System.out.println("Deployment REJECTED");
                return;
            }

            System.out.println("Deployment APPROVED");

            System.out.println("\n4. Inference");
            manager.inference(new double[]{0.8, 0.7});

            System.out.println("\n5. Production Monitoring");
            manager.monitor(monitoring);

            System.out.println("\n6. Model Report");
            manager.report();

        } catch (IllegalArgumentException |
                 IllegalStateException error) {
            System.err.println("ERROR: " + error.getMessage());
            System.exit(1);
        }
    }
}
