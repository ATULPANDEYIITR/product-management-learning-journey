"use strict";

/*
 * B2B Product Management
 * Enterprise Deal Readiness and Risk Assessment
 *
 * Evaluates:
 * - Enterprise buying stakeholders
 * - Procurement requirements
 * - Sales pipeline progression
 * - Contract approval
 * - Deal readiness and commercial risks
 */

const VALID_STAGES = {
    discovery: 0,
    evaluation: 0,
    proposal: 15,
    negotiation: 15,
    "closed-won": 15,
    "closed-lost": 0
};

function parseBoolean(value) {
    const normalized = String(value).trim().toLowerCase();

    if (["yes", "true", "1"].includes(normalized)) {
        return true;
    }

    if (["no", "false", "0"].includes(normalized)) {
        return false;
    }

    throw new Error("Boolean values must be yes or no.");
}

function assessDeal(data) {
    const required = [
        "account",
        "stage",
        "contract_value",
        "sales_cycle_days",
        "economic_buyer",
        "champion",
        "procurement_complete",
        "legal_approved"
    ];

    for (const field of required) {
        if (
            !Object.prototype.hasOwnProperty.call(data, field) ||
            data[field] === undefined ||
            data[field] === null
        ) {
            throw new Error(`Missing required field: ${field}`);
        }
    }

    const account = String(data.account).trim();

    if (!account || account.length > 150) {
        throw new Error("Account must contain 1-150 characters.");
    }

    const stage = String(data.stage).trim().toLowerCase();

    if (!Object.hasOwn(VALID_STAGES, stage)) {
        throw new Error("Invalid sales pipeline stage.");
    }

    const contractValue = Number(data.contract_value);

    if (!Number.isFinite(contractValue) || contractValue <= 0) {
        throw new Error("Contract value must be positive and finite.");
    }

    const salesCycleDays = Number(data.sales_cycle_days);

    if (
        !Number.isInteger(salesCycleDays) ||
        salesCycleDays < 1 ||
        salesCycleDays > 730
    ) {
        throw new Error("Sales cycle must be an integer from 1 to 730.");
    }

    const economicBuyer = parseBoolean(data.economic_buyer);
    const champion = parseBoolean(data.champion);
    const procurement = parseBoolean(data.procurement_complete);
    const legal = parseBoolean(data.legal_approved);

    if (stage === "closed-lost") {
        return {
            account,
            stage,
            contract_value: contractValue,
            readiness_score: 0,
            risk: "Closed Lost",
            contract_ready: false,
            recommendations: ["Review opportunity loss reasons."]
        };
    }

    const score =
        (economicBuyer ? 25 : 0) +
        (champion ? 20 : 0) +
        (procurement ? 20 : 0) +
        (legal ? 20 : 0) +
        VALID_STAGES[stage];

    const risk =
        score >= 75 ? "Low" :
        score >= 50 ? "Medium" :
        "High";

    const contractReady =
        economicBuyer && procurement && legal;

    const recommendations = [];

    if (!economicBuyer) {
        recommendations.push("Identify and engage the economic buyer.");
    }

    if (!champion) {
        recommendations.push("Develop an internal enterprise champion.");
    }

    if (!procurement) {
        recommendations.push("Complete procurement requirements.");
    }

    if (!legal) {
        recommendations.push("Obtain legal and contract approval.");
    }

    if (["discovery", "evaluation"].includes(stage)) {
        recommendations.push(
            "Advance technical and business evaluation."
        );
    }

    if (salesCycleDays >= 180) {
        recommendations.push(
            "Investigate extended sales cycle and decision blockers."
        );
    }

    if (recommendations.length === 0) {
        recommendations.push(
            "Maintain stakeholder alignment and prepare contract execution."
        );
    }

    return {
        account,
        stage,
        contract_value: contractValue,
        sales_cycle_days: salesCycleDays,
        readiness_score: score,
        risk,
        contract_ready: contractReady,
        recommendations
    };
}

function main() {
    const argumentsList = process.argv.slice(2);

    if (argumentsList.length === 0) {
        throw new Error(
            "Provide input as a JSON object argument."
        );
    }

    const input = JSON.parse(argumentsList.join(" "));
    const result = assessDeal(input);

    process.stdout.write(
        JSON.stringify(result, null, 4) + "\n"
    );
}

if (require.main === module) {
    try {
        main();
    } catch (error) {
        console.error(JSON.stringify({
            error: error.message
        }, null, 4));

        process.exitCode = 1;
    }
}

module.exports = { assessDeal };
