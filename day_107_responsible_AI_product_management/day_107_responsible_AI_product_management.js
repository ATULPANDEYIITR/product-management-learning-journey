"use strict";

/*
 * Responsible AI Product Management
 * Six-dimensional AI product release assessment.
 */

const readline = require("node:readline");

const DIMENSIONS = [
    "Bias",
    "Fairness",
    "Explainability",
    "Privacy",
    "Safety",
    "Governance"
];

const THRESHOLD = 70;
const BLOCK_THRESHOLD = 50;
const APPROVAL_THRESHOLD = 80;

class ResponsibleAIAssessor {
    constructor(assessments) {
        this.assessments = assessments;
        this.validate();
    }

    validate() {
        if (!this.assessments ||
            typeof this.assessments !== "object" ||
            Array.isArray(this.assessments)) {
            throw new Error("Invalid assessment data.");
        }

        const keys = Object.keys(this.assessments).sort();
        const expected = [...DIMENSIONS].sort();

        if (JSON.stringify(keys) !== JSON.stringify(expected)) {
            throw new Error("Exactly six assessment dimensions are required.");
        }

        for (const dimension of DIMENSIONS) {
            const item = this.assessments[dimension];

            if (!item || typeof item !== "object") {
                throw new Error(`Invalid data for ${dimension}.`);
            }

            if (typeof item.score !== "number" ||
                !Number.isFinite(item.score) ||
                item.score < 0 ||
                item.score > 100) {
                throw new Error(
                    `${dimension} score must be between 0 and 100.`
                );
            }

            if (typeof item.evidenceAvailable !== "boolean") {
                throw new Error(
                    `${dimension} evidence status must be boolean.`
                );
            }
        }
    }

    evaluate() {
        const scores = DIMENSIONS.map(
            name => this.assessments[name].score
        );

        const average =
            scores.reduce((total, score) => total + score, 0) /
            DIMENSIONS.length;

        const missingEvidence = DIMENSIONS.filter(
            name => !this.assessments[name].evidenceAvailable
        );

        const weakDimensions = DIMENSIONS.filter(
            name => this.assessments[name].score < THRESHOLD
        );

        const criticalDimensions = DIMENSIONS.filter(
            name => this.assessments[name].score < BLOCK_THRESHOLD
        );

        let decision;

        if (missingEvidence.length > 0 ||
            criticalDimensions.length > 0) {
            decision = "BLOCK";
        } else if (
            average >= APPROVAL_THRESHOLD &&
            weakDimensions.length === 0
        ) {
            decision = "APPROVE";
        } else {
            decision = "CONDITIONAL APPROVAL";
        }

        return {
            averageScore: Number(average.toFixed(2)),
            decision,
            missingEvidence,
            weakDimensions,
            criticalDimensions
        };
    }

    displayReport() {
        const result = this.evaluate();

        console.log("\n" + "=".repeat(60));
        console.log("RESPONSIBLE AI PRODUCT ASSESSMENT");
        console.log("=".repeat(60));

        for (const dimension of DIMENSIONS) {
            const item = this.assessments[dimension];

            console.log(
                `${dimension.padEnd(20)} ` +
                `Score: ${item.score.toFixed(2).padStart(6)} ` +
                `Evidence: ${
                    item.evidenceAvailable ? "AVAILABLE" : "MISSING"
                }`
            );
        }

        console.log("-".repeat(60));
        console.log(`Overall Score: ${result.averageScore}/100`);
        console.log(`Release Decision: ${result.decision}`);
        console.log("Missing Evidence:", result.missingEvidence);
        console.log("Weak Dimensions:", result.weakDimensions);
        console.log("Critical Dimensions:", result.criticalDimensions);
        console.log("=".repeat(60));
    }
}

async function ask(question) {
    const answer = await new Promise(resolve => {
        rl.question(question, resolve);
    });

    return answer.trim();
}

const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout
});

async function main() {
    try {
        const assessments = {};

        console.log("Responsible AI Product Assessment");
        console.log("Enter scores from 0 to 100.");

        for (const dimension of DIMENSIONS) {
            const scoreInput = await ask(`\n${dimension} score: `);
            const score = Number(scoreInput);

            if (
                scoreInput === "" ||
                !Number.isFinite(score) ||
                score < 0 ||
                score > 100
            ) {
                throw new Error(`Invalid score for ${dimension}.`);
            }

            const evidence = (
                await ask(`${dimension} evidence available? (yes/no): `)
            ).toLowerCase();

            if (!["yes", "no"].includes(evidence)) {
                throw new Error("Evidence must be yes or no.");
            }

            assessments[dimension] = {
                score,
                evidenceAvailable: evidence === "yes"
            };
        }

        new ResponsibleAIAssessor(assessments).displayReport();

    } catch (error) {
        console.error("Assessment error:", error.message);
        process.exitCode = 1;
    } finally {
        rl.close();
    }
}

main();
