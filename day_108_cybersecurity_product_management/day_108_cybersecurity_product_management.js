"use strict";
/* Day 108: Cybersecurity Product Management. Standard-library-only Node.js implementation. */
const FACTORS = [
    { name: "Threat modelling", weight: 20, score: 72, evidenceAvailable: true },
    { name: "Authentication and identity", weight: 20, score: 84, evidenceAvailable: true },
    { name: "Authorization boundaries", weight: 15, score: 76, evidenceAvailable: true },
    { name: "Vulnerability management", weight: 15, score: 58, evidenceAvailable: true },
    { name: "Security requirements", weight: 15, score: 80, evidenceAvailable: true },
    { name: "Incident readiness", weight: 15, score: 65, evidenceAvailable: true }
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

function main() {
    const r = evaluate(FACTORS);
    console.log("=".repeat(72));
    console.log("DAY 108: CYBERSECURITY PRODUCT MANAGEMENT");
    console.log("=".repeat(72));
    console.log("Weighted score :", r.weightedScore + "/100");
    console.log("Recommendation :", r.decision);
    console.log("Evidence gaps  :", r.missing.join(", ") || "None");
    console.log("Improvement gaps:", r.weak.join(", ") || "None");
    console.log("Critical gaps  :", r.critical.join(", ") || "None");


    console.log("\nInspect individual factors and evidence before acting.");
}
if (require.main === module) {
    try { main(); } catch (error) { console.error("Assessment failed:", error.message); process.exitCode = 1; }
}
