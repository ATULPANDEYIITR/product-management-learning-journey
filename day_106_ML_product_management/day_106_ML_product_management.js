"use strict";

/*
 * ML Product Management Lifecycle
 * Training, validation, inference, deployment, and monitoring.
 *
 * Dependencies: Node.js built-in modules only.
 * Run: node ml_product_management.js
 */

class MLProductManager {
    constructor({
        learningRate = 0.5,
        epochs = 500,
        deploymentThreshold = 0.80
    } = {}) {
        if (!Number.isFinite(learningRate) ||
            learningRate <= 0 || learningRate > 1) {
            throw new RangeError("Invalid learning rate.");
        }

        if (!Number.isInteger(epochs) ||
            epochs <= 0 || epochs > 100000) {
            throw new RangeError("Invalid epoch count.");
        }

        if (!Number.isFinite(deploymentThreshold) ||
            deploymentThreshold < 0 || deploymentThreshold > 1) {
            throw new RangeError("Invalid deployment threshold.");
        }

        this.learningRate = learningRate;
        this.epochs = epochs;
        this.deploymentThreshold = deploymentThreshold;

        this.weights = [0, 0];
        this.bias = 0;
        this.trained = false;
        this.deployed = false;
        this.trainingLoss = null;
        this.validationMetrics = null;
        this.version = "1.0.0";
    }

    static generateData(start, end) {
        if (!Number.isInteger(start) ||
            !Number.isInteger(end) ||
            start < 0 || end <= start) {
            throw new RangeError("Invalid dataset range.");
        }

        const data = [];

        for (let i = start; i < end; i++) {
            const x1 = (i % 10) / 10;
            const x2 = ((i * 7) % 11) / 10;

            const label = Number(1.4 * x1 + 0.9 * x2 > 1.0);

            data.push({
                id: i,
                features: [x1, x2],
                label
            });
        }

        return data;
    }

    static validateData(data) {
        if (!Array.isArray(data) || data.length === 0) {
            throw new TypeError("Dataset must be a nonempty array.");
        }

        const ids = new Set();

        for (const sample of data) {
            if (!Number.isSafeInteger(sample.id) ||
                ids.has(sample.id)) {
                throw new TypeError("Invalid or duplicate sample ID.");
            }

            ids.add(sample.id);

            if (!Array.isArray(sample.features) ||
                sample.features.length !== 2 ||
                !sample.features.every(Number.isFinite)) {
                throw new TypeError("Invalid feature vector.");
            }

            if (sample.label !== 0 && sample.label !== 1) {
                throw new TypeError("Labels must be binary.");
            }
        }
    }

    static sigmoid(value) {
        if (value >= 0) {
            return 1 / (1 + Math.exp(-Math.min(value, 700)));
        }

        const exponential = Math.exp(Math.max(value, -700));
        return exponential / (1 + exponential);
    }

    static validateFeatures(features) {
        if (!Array.isArray(features) ||
            features.length !== 2 ||
            !features.every(Number.isFinite)) {
            throw new TypeError("Exactly two finite features are required.");
        }
    }

    predictProbability(features) {
        if (!this.trained) {
            throw new Error("Model has not been trained.");
        }

        MLProductManager.validateFeatures(features);

        const score =
            this.weights[0] * features[0] +
            this.weights[1] * features[1] +
            this.bias;

        return MLProductManager.sigmoid(score);
    }

    predict(features) {
        return Number(this.predictProbability(features) >= 0.5);
    }

    train(data) {
        MLProductManager.validateData(data);

        this.weights = [0, 0];
        this.bias = 0;

        const count = data.length;

        for (let epoch = 0; epoch < this.epochs; epoch++) {
            const gradients = [0, 0];
            let biasGradient = 0;

            for (const sample of data) {
                const score =
                    this.weights[0] * sample.features[0] +
                    this.weights[1] * sample.features[1] +
                    this.bias;

                const error =
                    MLProductManager.sigmoid(score) - sample.label;

                gradients[0] += error * sample.features[0];
                gradients[1] += error * sample.features[1];
                biasGradient += error;
            }

            for (let j = 0; j < 2; j++) {
                this.weights[j] -=
                    this.learningRate * gradients[j] / count;
            }

            this.bias -= this.learningRate * biasGradient / count;
        }

        this.trained = true;
        this.trainingLoss = this.calculateLoss(data);
    }

    calculateLoss(data) {
        if (!this.trained) {
            throw new Error("Model has not been trained.");
        }

        const epsilon = 1e-12;
        let loss = 0;

        for (const sample of data) {
            const p = Math.min(
                Math.max(
                    this.predictProbability(sample.features),
                    epsilon
                ),
                1 - epsilon
            );

            loss -=
                sample.label * Math.log(p) +
                (1 - sample.label) * Math.log(1 - p);
        }

        return loss / data.length;
    }

    evaluate(data) {
        MLProductManager.validateData(data);

        let tp = 0;
        let tn = 0;
        let fp = 0;
        let fn = 0;

        for (const sample of data) {
            const prediction = this.predict(sample.features);

            if (prediction === 1 && sample.label === 1) tp++;
            else if (prediction === 0 && sample.label === 0) tn++;
            else if (prediction === 1 && sample.label === 0) fp++;
            else fn++;
        }

        const accuracy = (tp + tn) / data.length;
        const precision = tp + fp ? tp / (tp + fp) : 0;
        const recall = tp + fn ? tp / (tp + fn) : 0;

        const f1Score = precision + recall
            ? 2 * precision * recall / (precision + recall)
            : 0;

        return {
            accuracy,
            precision,
            recall,
            f1Score,
            truePositive: tp,
            trueNegative: tn,
            falsePositive: fp,
            falseNegative: fn
        };
    }

    deploy(metrics) {
        if (!this.trained) {
            throw new Error("Cannot deploy an untrained model.");
        }

        this.validationMetrics = metrics;

        this.deployed =
            metrics.accuracy >= this.deploymentThreshold &&
            metrics.f1Score >= this.deploymentThreshold;

        return this.deployed;
    }

    inference(features) {
        if (!this.deployed) {
            throw new Error("Model is not deployed.");
        }

        const probability = this.predictProbability(features);

        return {
            prediction: Number(probability >= 0.5),
            probability: Number(probability.toFixed(6)),
            modelVersion: this.version
        };
    }

    monitor(data) {
        if (!this.deployed) {
            throw new Error("Cannot monitor an undeployed model.");
        }

        const metrics = this.evaluate(data);
        const logLoss = this.calculateLoss(data);

        const alerts = [];

        if (metrics.accuracy < this.deploymentThreshold) {
            alerts.push("Accuracy below deployment threshold.");
        }

        if (metrics.f1Score < this.deploymentThreshold) {
            alerts.push("F1 score below deployment threshold.");
        }

        return {
            accuracy: metrics.accuracy,
            precision: metrics.precision,
            recall: metrics.recall,
            f1Score: metrics.f1Score,
            logLoss,
            alerts,
            status: alerts.length ? "WARNING" : "HEALTHY"
        };
    }

    report() {
        return {
            version: this.version,
            weights: this.weights,
            bias: this.bias,
            trainingLoss: this.trainingLoss,
            deployed: this.deployed,
            validationMetrics: this.validationMetrics
        };
    }
}

function main() {
    try {
        const manager = new MLProductManager();

        const training = MLProductManager.generateData(0, 30);
        const validation = MLProductManager.generateData(30, 40);
        const monitoring = MLProductManager.generateData(40, 50);

        console.log("\n=== ML PRODUCT MANAGEMENT ===");

        console.log("\n1. Training");
        manager.train(training);
        console.log("Training loss:", manager.trainingLoss);

        console.log("\n2. Validation");
        const metrics = manager.evaluate(validation);
        console.log(JSON.stringify(metrics, null, 2));

        console.log("\n3. Deployment");
        const approved = manager.deploy(metrics);
        console.log(approved ? "APPROVED" : "REJECTED");

        if (!approved) return;

        console.log("\n4. Inference");
        console.log(manager.inference([0.8, 0.7]));

        console.log("\n5. Production Monitoring");
        console.log(manager.monitor(monitoring));

        console.log("\n6. Model Report");
        console.log(JSON.stringify(manager.report(), null, 2));

    } catch (error) {
        console.error("ERROR:", error.message);
        process.exitCode = 1;
    }
}

main();
