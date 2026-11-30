"use strict";

/*
 * Statistical Thinking and Analytical Decision Engine
 *
 * Runtime: Node.js 18+
 *
 * Implements:
 * - Descriptive statistics
 * - Mean, median, mode and quantiles
 * - Sample and population variance
 * - Probability distributions
 * - Normal probability calculations
 * - Confidence intervals
 * - Bootstrap resampling
 * - Pearson and Spearman correlation
 * - Outlier detection
 * - Event-driven statistical monitoring
 * - Statistical policy evaluation
 * - JSON reporting
 */

const fs = require("node:fs/promises");
const { EventEmitter } = require("node:events");

class StatisticalError extends Error {}
class ValidationError extends StatisticalError {}
class InsufficientDataError extends StatisticalError {}

function validateData(data, minimum = 1) {
    if (!Array.isArray(data) || data.length < minimum) {
        throw new InsufficientDataError(
            `At least ${minimum} observations are required.`
        );
    }

    for (const value of data) {
        if (typeof value !== "number" || !Number.isFinite(value)) {
            throw new ValidationError(
                "All observations must be finite numbers."
            );
        }
    }

    return data;
}

function mean(data) {
    validateData(data);

    // Compensated summation reduces floating-point accumulation error.
    let sum = 0;
    let compensation = 0;

    for (const value of data) {
        const adjusted = value - compensation;
        const next = sum + adjusted;
        compensation = (next - sum) - adjusted;
        sum = next;
    }

    return sum / data.length;
}

function quantile(data, probability) {
    validateData(data);

    if (!Number.isFinite(probability) ||
        probability < 0 || probability > 1) {
        throw new ValidationError("Invalid quantile probability.");
    }

    const sorted = [...data].sort((a, b) => a - b);
    const position = (sorted.length - 1) * probability;

    const lower = Math.floor(position);
    const upper = Math.ceil(position);

    if (lower === upper) return sorted[lower];

    const fraction = position - lower;

    return sorted[lower] * (1 - fraction) +
        sorted[upper] * fraction;
}

function median(data) {
    return quantile(data, 0.5);
}

function mode(data) {
    validateData(data);

    const counts = new Map();

    for (const value of data) {
        counts.set(value, (counts.get(value) || 0) + 1);
    }

    const maximum = Math.max(...counts.values());

    const modes = [...counts.entries()]
        .filter(([, frequency]) => frequency === maximum)
        .map(([value]) => value);

    return modes.length === 1 ? modes[0] : null;
}

function variance(data, sample = true) {
    validateData(data, sample ? 2 : 1);

    const average = mean(data);
    const squaredDifferences = data.map(
        value => (value - average) ** 2
    );

    const denominator = data.length - (sample ? 1 : 0);

    return squaredDifferences.reduce(
        (sum, value) => sum + value, 0
    ) / denominator;
}

function standardDeviation(data, sample = true) {
    return Math.sqrt(variance(data, sample));
}

function descriptiveStatistics(data) {
    validateData(data);

    const average = mean(data);
    const med = median(data);
    const q1 = quantile(data, 0.25);
    const q3 = quantile(data, 0.75);
    const populationVariance = variance(data, false);

    return Object.freeze({
        count: data.length,
        mean: average,
        median: med,
        mode: mode(data),
        minimum: Math.min(...data),
        maximum: Math.max(...data),
        range: Math.max(...data) - Math.min(...data),
        populationVariance,
        sampleVariance: data.length >= 2
            ? variance(data, true)
            : null,
        populationStandardDeviation: Math.sqrt(populationVariance),
        sampleStandardDeviation: data.length >= 2
            ? standardDeviation(data, true)
            : null,
        q1,
        q3,
        interquartileRange: q3 - q1,
        coefficientOfVariation: average === 0
            ? null
            : Math.sqrt(populationVariance) /
                Math.abs(average) * 100
    });
}

function covariance(x, y, sample = true) {
    validateData(x, 2);
    validateData(y, 2);

    if (x.length !== y.length) {
        throw new ValidationError("Dataset lengths must match.");
    }

    const mx = mean(x);
    const my = mean(y);

    let total = 0;

    for (let i = 0; i < x.length; i++) {
        total += (x[i] - mx) * (y[i] - my);
    }

    return total / (x.length - (sample ? 1 : 0));
}

function pearsonCorrelation(x, y) {
    validateData(x, 2);
    validateData(y, 2);

    if (x.length !== y.length) {
        throw new ValidationError("Dataset lengths must match.");
    }

    const mx = mean(x);
    const my = mean(y);

    let numerator = 0;
    let sumX = 0;
    let sumY = 0;

    for (let i = 0; i < x.length; i++) {
        const dx = x[i] - mx;
        const dy = y[i] - my;

        numerator += dx * dy;
        sumX += dx * dx;
        sumY += dy * dy;
    }

    if (sumX === 0 || sumY === 0) {
        throw new ValidationError(
            "Correlation is undefined for constant variables."
        );
    }

    const coefficient = Math.max(
        -1,
        Math.min(1, numerator / Math.sqrt(sumX * sumY))
    );

    const magnitude = Math.abs(coefficient);

    const strength =
        magnitude < 0.2 ? "negligible" :
        magnitude < 0.4 ? "weak" :
        magnitude < 0.6 ? "moderate" :
        magnitude < 0.8 ? "strong" : "very strong";

    return Object.freeze({
        coefficient,
        covariance: covariance(x, y),
        strength,
        direction: coefficient > 0
            ? "positive"
            : coefficient < 0 ? "negative" : "none"
    });
}

function calculateRanks(data) {
    const ordered = data
        .map((value, index) => ({ value, index }))
        .sort((a, b) => a.value - b.value);

    const ranks = new Array(data.length);

    let index = 0;

    while (index < ordered.length) {
        let end = index + 1;

        while (
            end < ordered.length &&
            ordered[end].value === ordered[index].value
        ) {
            end++;
        }

        const averageRank = (index + 1 + end) / 2;

        for (let position = index; position < end; position++) {
            ranks[ordered[position].index] = averageRank;
        }

        index = end;
    }

    return ranks;
}

function spearmanCorrelation(x, y) {
    validateData(x, 2);
    validateData(y, 2);

    if (x.length !== y.length) {
        throw new ValidationError("Dataset lengths must match.");
    }

    return pearsonCorrelation(
        calculateRanks(x),
        calculateRanks(y)
    ).coefficient;
}

function normalPDF(value, meanValue = 0, stdDev = 1) {
    if (!Number.isFinite(stdDev) || stdDev <= 0) {
        throw new ValidationError("Standard deviation must be positive.");
    }

    const z = (value - meanValue) / stdDev;

    return Math.exp(-0.5 * z * z) /
        (stdDev * Math.sqrt(2 * Math.PI));
}

// Numerical approximation of the standard normal CDF.
function normalCDF(value) {
    const sign = value < 0 ? -1 : 1;
    const x = Math.abs(value) / Math.sqrt(2);

    const t = 1 / (1 + 0.3275911 * x);

    const erf = 1 -
        (((((1.061405429 * t - 1.453152027) * t)
        + 1.421413741) * t - 0.284496736) * t
        + 0.254829592) * t * Math.exp(-x * x);

    return 0.5 * (1 + sign * erf);
}

function normalProbability(value, meanValue = 0, stdDev = 1) {
    if (stdDev <= 0) {
        throw new ValidationError("Standard deviation must be positive.");
    }

    return normalCDF((value - meanValue) / stdDev);
}

function confidenceInterval(
    data,
    confidenceLevel = 0.95,
    populationStdDev = null
) {
    validateData(data, 2);

    const criticalValues = new Map([
        [0.90, 1.644854],
        [0.95, 1.959964],
        [0.98, 2.326348],
        [0.99, 2.575829]
    ]);

    if (!criticalValues.has(confidenceLevel)) {
        throw new ValidationError("Unsupported confidence level.");
    }

    if (
        populationStdDev !== null &&
        (!Number.isFinite(populationStdDev) || populationStdDev <= 0)
    ) {
        throw new ValidationError("Invalid population deviation.");
    }

    const estimate = mean(data);

    const deviation = populationStdDev === null
        ? standardDeviation(data, true)
        : populationStdDev;

    const standardError = deviation / Math.sqrt(data.length);
    const margin = criticalValues.get(confidenceLevel) * standardError;

    return Object.freeze({
        estimate,
        lower: estimate - margin,
        upper: estimate + margin,
        confidenceLevel,
        method: populationStdDev === null
            ? "Normal approximation using sample deviation"
            : "Normal interval with known population deviation"
    });
}

// Deterministic pseudo-random number generator.
class RandomGenerator {
    constructor(seed = 42) {
        this.state = seed >>> 0;
    }

    next() {
        this.state = (
            Math.imul(1664525, this.state) + 1013904223
        ) >>> 0;

        return this.state / 4294967296;
    }

    normal(meanValue = 0, stdDev = 1) {
        const u1 = Math.max(this.next(), Number.EPSILON);
        const u2 = this.next();

        return meanValue + stdDev *
            Math.sqrt(-2 * Math.log(u1)) *
            Math.cos(2 * Math.PI * u2);
    }
}

function bootstrapConfidenceInterval(
    data,
    confidenceLevel = 0.95,
    repetitions = 5000,
    seed = 42
) {
    validateData(data, 2);

    if (confidenceLevel <= 0 || confidenceLevel >= 1) {
        throw new ValidationError("Invalid confidence level.");
    }

    if (!Number.isInteger(repetitions) || repetitions < 100) {
        throw new ValidationError("At least 100 resamples are required.");
    }

    const rng = new RandomGenerator(seed);
    const estimates = new Array(repetitions);

    for (let repetition = 0; repetition < repetitions; repetition++) {
        let sum = 0;

        for (let i = 0; i < data.length; i++) {
            const index = Math.floor(rng.next() * data.length);
            sum += data[index];
        }

        estimates[repetition] = sum / data.length;
    }

    const alpha = (1 - confidenceLevel) / 2;

    return Object.freeze({
        estimate: mean(data),
        lower: quantile(estimates, alpha),
        upper: quantile(estimates, 1 - alpha),
        confidenceLevel,
        repetitions,
        method: "Percentile bootstrap"
    });
}

function detectOutliers(data) {
    validateData(data, 2);

    const q1 = quantile(data, 0.25);
    const q3 = quantile(data, 0.75);
    const iqr = q3 - q1;

    const lower = q1 - 1.5 * iqr;
    const upper = q3 + 1.5 * iqr;

    return data.filter(value => value < lower || value > upper);
}

class DistributionSimulator {
    constructor(seed = 42) {
        this.random = new RandomGenerator(seed);
    }

    generate(type, count, parameters = {}) {
        if (!Number.isInteger(count) || count <= 0 || count > 1000000) {
            throw new ValidationError("Invalid sample size.");
        }

        const result = [];

        switch (type) {
            case "normal": {
                const meanValue = parameters.mean ?? 0;
                const stdDev = parameters.stdDev ?? 1;

                if (stdDev <= 0) {
                    throw new ValidationError("Invalid deviation.");
                }

                for (let i = 0; i < count; i++) {
                    result.push(
                        this.random.normal(meanValue, stdDev)
                    );
                }

                break;
            }

            case "uniform": {
                const lower = parameters.lower ?? 0;
                const upper = parameters.upper ?? 1;

                if (lower >= upper) {
                    throw new ValidationError("Invalid uniform boundaries.");
                }

                for (let i = 0; i < count; i++) {
                    result.push(
                        lower + this.random.next() * (upper - lower)
                    );
                }

                break;
            }

            case "bernoulli": {
                const probability = parameters.probability ?? 0.5;

                if (probability < 0 || probability > 1) {
                    throw new ValidationError("Invalid probability.");
                }

                for (let i = 0; i < count; i++) {
                    result.push(
                        this.random.next() < probability ? 1 : 0
                    );
                }

                break;
            }

            case "exponential": {
                const rate = parameters.rate ?? 1;

                if (rate <= 0) {
                    throw new ValidationError("Invalid exponential rate.");
                }

                for (let i = 0; i < count; i++) {
                    result.push(
                        -Math.log(1 - this.random.next()) / rate
                    );
                }

                break;
            }

            default:
                throw new ValidationError("Unknown distribution.");
        }

        return result;
    }
}

// Event-driven monitoring of statistical observations.
class StatisticalMonitor extends EventEmitter {
    constructor(configuration = {}) {
        super();

        this.maxObservations = configuration.maxObservations ?? 10000;
        this.observations = [];
        this.threshold = configuration.meanThreshold ?? Infinity;

        if (
            !Number.isInteger(this.maxObservations) ||
            this.maxObservations <= 0
        ) {
            throw new ValidationError("Invalid observation capacity.");
        }
    }

    record(value) {
        if (!Number.isFinite(value)) {
            throw new ValidationError("Observation must be finite.");
        }

        this.observations.push(value);

        if (this.observations.length > this.maxObservations) {
            this.observations.shift();
        }

        this.emit("observation", value);

        if (this.observations.length >= 2) {
            const currentMean = mean(this.observations);

            if (currentMean > this.threshold) {
                this.emit("thresholdExceeded", {
                    currentMean,
                    threshold: this.threshold,
                    count: this.observations.length
                });
            }
        }
    }

    snapshot() {
        if (this.observations.length === 0) {
            throw new InsufficientDataError("No observations recorded.");
        }

        return descriptiveStatistics(this.observations);
    }
}

class StatisticalPolicyEngine {
    static evaluate(dataset) {
        const metrics = descriptiveStatistics(dataset);

        const confidence = dataset.length >= 2
            ? confidenceInterval(dataset)
            : null;

        return Object.freeze({
            sampleSizeAdequate: dataset.length >= 30,
            confidenceIntervalAvailable: confidence !== null,
            highVariability: metrics.coefficientOfVariation !== null &&
                metrics.coefficientOfVariation > 25,
            outlierCount: detectOutliers(dataset).length,
            metrics,
            confidence
        });
    }
}

async function saveReport(report, filename = "statistical_report.json") {
    if (!filename.endsWith(".json")) {
        throw new ValidationError("Only JSON reports are supported.");
    }

    const content = JSON.stringify(report, null, 2);

    await fs.writeFile(filename, content, {
        encoding: "utf8",
        flag: "wx",
        mode: 0o600
    });
}

async function runTests() {
    const values = [1, 2, 3, 4, 5];

    console.assert(mean(values) === 3);
    console.assert(median(values) === 3);
    console.assert(quantile(values, 0.5) === 3);
    console.assert(variance(values, false) === 2);
    console.assert(pearsonCorrelation(values, [2, 4, 6, 8, 10]).coefficient === 1);
    console.assert(spearmanCorrelation(values, [10, 8, 6, 4, 2]) === -1);

    let rejected = false;

    try {
        pearsonCorrelation([1, 1, 1], [2, 3, 4]);
    } catch (error) {
        rejected = error instanceof ValidationError;
    }

    console.assert(rejected, "Constant-variable correlation must fail.");

    console.log("Statistical validation tests passed.");
}

async function main() {
    const sales = [
        120, 135, 142, 128, 150,
        165, 138, 145, 155, 132,
        148, 160, 125, 152, 140,
        175, 130, 145, 158, 138
    ];

    const advertising = [
        10, 12, 13, 11, 14,
        16, 12, 13, 15, 11,
        14, 16, 10, 15, 13,
        18, 11, 14, 16, 12
    ];

    console.log("\nSTATISTICAL ANALYSIS ENGINE");
    console.log("===========================");

    const metrics = descriptiveStatistics(sales);

    console.log("\nDescriptive statistics:");
    console.table(metrics);

    console.log("\nCorrelation:");
    console.table(pearsonCorrelation(advertising, sales));

    console.log(
        "Spearman correlation:",
        spearmanCorrelation(advertising, sales)
    );

    console.log("\nConfidence interval:");
    console.table(confidenceInterval(sales));

    console.log("\nBootstrap interval:");
    console.table(bootstrapConfidenceInterval(sales));

    console.log("\nDistribution probability:");
    console.log("P(X <= 160):", normalProbability(
        160,
        metrics.mean,
        metrics.populationStandardDeviation
    ));

    console.log("\nOutliers:", detectOutliers([...sales, 500]));

    const simulator = new DistributionSimulator();

    const simulated = simulator.generate(
        "normal",
        1000,
        { mean: 100, stdDev: 15 }
    );

    console.log("\nSimulated normal distribution:");
    console.table(descriptiveStatistics(simulated));

    const monitor = new StatisticalMonitor({
        maxObservations: 100,
        meanThreshold: 150
    });

    monitor.on("thresholdExceeded", event => {
        console.log("Statistical threshold alert:", event);
    });

    monitor.on("observation", value => {
        if (value < 0) {
            console.warn("Negative observation received:", value);
        }
    });

    for (const value of sales) {
        monitor.record(value);
    }

    console.log("\nMonitoring snapshot:");
    console.table(monitor.snapshot());

    const policy = StatisticalPolicyEngine.evaluate(sales);

    console.log("\nPolicy evaluation:");
    console.dir(policy, { depth: 2 });

    const report = {
        descriptive: metrics,
        correlation: pearsonCorrelation(advertising, sales),
        confidenceInterval: confidenceInterval(sales),
        bootstrap: bootstrapConfidenceInterval(sales),
        policy
    };

    try {
        await saveReport(report);
        console.log("\nReport saved successfully.");
    } catch (error) {
        if (error.code === "EEXIST") {
            console.log("\nExisting report preserved.");
        } else {
            throw error;
        }
    }

    await runTests();
}

if (require.main === module) {
    main().catch(error => {
        console.error("Analysis failed:", error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    mean,
    median,
    mode,
    quantile,
    variance,
    standardDeviation,
    descriptiveStatistics,
    covariance,
    pearsonCorrelation,
    spearmanCorrelation,
    normalPDF,
    normalProbability,
    confidenceInterval,
    bootstrapConfidenceInterval,
    detectOutliers,
    DistributionSimulator,
    StatisticalMonitor,
    StatisticalPolicyEngine
};
