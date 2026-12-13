"use strict";

/*
 * AI Product Management: ML Product Readiness Assessment
 *
 * Evaluates data requirements, model evaluation, limitations,
 * fairness, deployment monitoring, privacy, and rollback.
 *
 * Input: 11 comma-separated values from standard input.
 */

const readline = require("node:readline");

const THRESHOLDS = Object.freeze({
    minRows: 1000,
    maxMissingRate: 0.10,
    minLabelCoverage: 0.80,
    minAuc: 0.75,
    maxDrift: 0.15,
    maxLatency: 500,
    maxFairnessGap: 0.10
});

function parseBoolean(value) {
    const normalized = value.trim().toLowerCase();

    if (["true", "1", "yes"].includes(normalized)) {
        return true;
    }

    if (["false", "0", "no"].includes(normalized)) {
        return false;
    }

    throw new Error(`Invalid boolean value: ${value}`);
}

function parseInput(line) {
    const values = line.split(",").map(value => value.trim());

    if (values.length !== 11) {
        throw new Error("Exactly 11 comma-separated values are required.");
    }

    const numericIndexes = Array.from({ length: 8 }, (_, i) => i);

    const numbers = numericIndexes.map(index => {
        if (values[index] === "") {
            throw new Error(`Numeric field ${index + 1} is empty.`);
        }

        const number = Number(values[index]);

        if (!Number.isFinite(number)) {
            throw new Error(`Invalid numeric field: ${values[index]}`);
        }

        return number;
    });

    const data = {
        dataRows: numbers[0],
        missingRate: numbers[1],
        labelCoverage: numbers[2],
        baselineAuc: numbers[3],
        candidateAuc: numbers[4],
        driftScore: numbers[5],
        latencyMs: numbers[6],
        fairnessGap: numbers[7],
        monitoringEnabled: parseBoolean(values[8]),
        privacyApproved: parseBoolean(values[9]),
        rollbackEnabled: parseBoolean(values[10])
    };

    validate(data);

    return data;
}

function validate(data) {
    if (!Number.isSafeInteger(data.dataRows) || data.dataRows < 0) {
        throw new Error("Data rows must be a non-negative safe integer.");
    }

    const boundedFields = [
        "missingRate",
        "labelCoverage",
        "baselineAuc",
        "candidateAuc",
        "driftScore",
        "fairnessGap"
    ];

    for (const field of boundedFields) {
        if (data[field] < 0 || data[field] > 1) {
            throw new Error(`${field} must be between 0 and 1.`);
        }
    }

    if (data.latencyMs < 0) {
        throw new Error("Latency cannot be negative.");
    }
}

function assess(data) {
    const checks = [
        {
            name: "Data volume",
            passed: data.dataRows >= THRESHOLDS.minRows,
            recommendation: "Collect at least 1,000 representative records."
        },
        {
            name: "Data completeness",
            passed: data.missingRate <= THRESHOLDS.maxMissingRate,
            recommendation: "Reduce missing data to 10% or less."
        },
        {
            name: "Label coverage",
            passed: data.labelCoverage >= THRESHOLDS.minLabelCoverage,
            recommendation: "Improve labeled-data coverage to at least 80%."
        },
        {
            name: "Model performance",
            passed: data.candidateAuc >= THRESHOLDS.minAuc,
            recommendation: "Improve candidate model AUC to at least 0.75."
        },
        {
            name: "Baseline comparison",
            passed: data.candidateAuc >= data.baselineAuc,
            recommendation: "Investigate candidate performance against baseline."
        },
        {
            name: "Data drift",
            passed: data.driftScore <= THRESHOLDS.maxDrift,
            recommendation: "Investigate and mitigate data drift."
        },
        {
            name: "Inference latency",
            passed: data.latencyMs <= THRESHOLDS.maxLatency,
            recommendation: "Optimize inference latency to 500 ms or less."
        },
        {
            name: "Fairness",
            passed: data.fairnessGap <= THRESHOLDS.maxFairnessGap,
            recommendation: "Investigate subgroup performance disparities."
        },
        {
            name: "Monitoring",
            passed: data.monitoringEnabled,
            recommendation: "Implement production monitoring."
        },
        {
            name: "Privacy approval",
            passed: data.privacyApproved,
            recommendation: "Complete privacy and data protection review."
        },
        {
            name: "Rollback readiness",
            passed: data.rollbackEnabled,
            recommendation: "Implement and test model rollback procedures."
        }
    ];

    const score = checks.filter(check => check.passed).length;

    const criticalReady =
        data.candidateAuc >= THRESHOLDS.minAuc &&
        data.monitoringEnabled &&
        data.privacyApproved &&
        data.rollbackEnabled;

    let decision;

    if (score >= 9 && criticalReady) {
        decision = "READY_FOR_CONTROLLED_RELEASE";
    } else if (score >= 6) {
        decision = "CONDITIONAL_RELEASE";
    } else {
        decision = "NOT_READY";
    }

    return {
        score,
        total: checks.length,
        decision,
        checks,
        recommendations: checks
            .filter(check => !check.passed)
            .map(check => check.recommendation)
    };
}

function display(result) {
    console.log("\nAI PRODUCT MANAGEMENT ASSESSMENT");
    console.log("=".repeat(45));

    for (const check of result.checks) {
        console.log(
            `[${check.passed ? "PASS" : "FAIL"}] ${check.name}`
        );
    }

    console.log(`\nReadiness score: ${result.score}/${result.total}`);
    console.log(`Decision: ${result.decision}`);

    console.log("\nRECOMMENDATIONS");

    if (result.recommendations.length === 0) {
        console.log("All assessment checks passed.");
    } else {
        result.recommendations.forEach((item, index) => {
            console.log(`${index + 1}. ${item}`);
        });
    }
}

function main() {
    console.log("AI PRODUCT MANAGEMENT - ML READINESS ASSESSMENT");
    console.log(
        "Enter: rows,missing,label,baseline_auc,candidate_auc," +
        "drift,latency,fairness,monitoring,privacy,rollback"
    );

    const rl = readline.createInterface({
        input: process.stdin,
        output: process.stdout,
        terminal: false
    });

    let inputReceived = false;

    rl.on("line", line => {
        if (inputReceived) {
            console.error("Only one input line is accepted.");
            rl.close();
            process.exitCode = 1;
            return;
        }

        inputReceived = true;

        try {
            const data = parseInput(line);
            display(assess(data));
        } catch (error) {
            console.error(`Input error: ${error.message}`);
            process.exitCode = 1;
        }

        rl.close();
    });

    rl.on("close", () => {
        if (!inputReceived) {
            console.error("Input cannot be empty.");
            process.exitCode = 1;
        }
    });
}

main();
