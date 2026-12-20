"use strict";
/* Day 109: Product Security. Standard-library-only Node.js implementation. */
const FACTORS = [
    { name: "Secure architecture", weight: 20, score: 82, evidenceAvailable: true },
    { name: "Privacy by design", weight: 15, score: 76, evidenceAvailable: true },
    { name: "Secure development lifecycle", weight: 20, score: 70, evidenceAvailable: true },
    { name: "Security testing", weight: 15, score: 64, evidenceAvailable: true },
    { name: "Dependency and supply-chain security", weight: 15, score: 60, evidenceAvailable: true },
    { name: "Incident response", weight: 15, score: 73, evidenceAvailable: true }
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
    console.log("DAY 109: PRODUCT SECURITY");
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
