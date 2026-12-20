"use strict";
/* Day 110: Advanced Product Economics. Standard-library-only Node.js implementation. */
const FACTORS = [
    { name: "Contribution margin quality", weight: 20, score: 74, evidenceAvailable: true },
    { name: "LTV and retention assumptions", weight: 20, score: 82, evidenceAvailable: true },
    { name: "CAC payback", weight: 15, score: 70, evidenceAvailable: true },
    { name: "Churn and expansion quality", weight: 15, score: 65, evidenceAvailable: true },
    { name: "Cost visibility", weight: 15, score: 72, evidenceAvailable: true },
    { name: "Pricing sensitivity", weight: 15, score: 60, evidenceAvailable: true }
];

function validateFactors(items) {
    if (!Array.isArray(items) || items.length === 0) throw new Error("At least one factor is required.");
    const names = new Set();
    for (const item of items) {
        if (!item.name || !item.name.trim() || names.has(item.name)) throw new Error("Blank or duplicate factor name.");
        names.add(item.name);
        if (!Number.isFinite(item.weight) || item.weight <= 0) throw new Error("Invalid weight.");
        if (!Number.isFinite(item.score) || item.score < 0 || item.score > 100) throw new Error("Invalid score.");
        if (typeof item.evidenceAvailable !== "boolean") throw new Error("Evidence status must be boolean.");
    }
}
function evaluate(items) {
    validateFactors(items);
    const totalWeight = items.reduce((sum, x) => sum + x.weight, 0);
    const score = items.reduce((sum, x) => sum + x.score * x.weight, 0) / totalWeight;
    const missing = items.filter(x => !x.evidenceAvailable).map(x => x.name);
    const weak = items.filter(x => x.score < 60).map(x => x.name);
    const critical = items.filter(x => x.score < 35).map(x => x.name);
    const decision = missing.length || critical.length ? "BLOCK" :
        (score >= 80 && !weak.length ? "PROCEED" : "CONDITIONAL");
    return { weightedScore: Number(score.toFixed(2)), decision, missing, weak, critical };
}

function unitEconomics(arpu, variableCost, cac, monthlyChurn) {
    const inputs = [arpu, variableCost, cac, monthlyChurn];
    if (!inputs.every(Number.isFinite) || arpu <= 0 || variableCost < 0 || cac < 0 ||
        monthlyChurn <= 0 || monthlyChurn > 1) throw new Error("Invalid unit-economics inputs.");
    const contribution = arpu - variableCost;
    if (contribution <= 0) throw new Error("Contribution must be positive.");
    const ltv = contribution / monthlyChurn;
    return { contribution, grossMarginPct: 100 * contribution / arpu, ltv,
        ltvToCac: cac === 0 ? Infinity : ltv / cac, cacPaybackMonths: cac / contribution };
}

function main() {
    const r = evaluate(FACTORS);
    console.log("=".repeat(72));
    console.log("DAY 110: ADVANCED PRODUCT ECONOMICS");
    console.log("=".repeat(72));
    console.log("Weighted score :", r.weightedScore + "/100");
    console.log("Recommendation :", r.decision);
    console.log("Evidence gaps  :", r.missing.join(", ") || "None");
    console.log("Improvement gaps:", r.weak.join(", ") || "None");
    console.log("Critical gaps  :", r.critical.join(", ") || "None");
    console.log("\nUNIT ECONOMICS (monthly, one currency unit)");
    console.log(unitEconomics(120, 30, 240, 0.05));


    console.log("\nInspect individual factors and evidence before acting.");
}
if (require.main === module) {
    try { main(); } catch (error) { console.error("Assessment failed:", error.message); process.exitCode = 1; }
}
