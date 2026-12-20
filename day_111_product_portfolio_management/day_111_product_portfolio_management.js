"use strict";
/* Day 111: Product Portfolio Management. Standard-library-only Node.js implementation. */
const FACTORS = [
    { name: "Strategic alignment", weight: 20, score: 85, evidenceAvailable: true },
    { name: "Customer and market value", weight: 15, score: 80, evidenceAvailable: true },
    { name: "Financial contribution", weight: 20, score: 75, evidenceAvailable: true },
    { name: "Execution feasibility", weight: 15, score: 68, evidenceAvailable: true },
    { name: "Portfolio balance", weight: 15, score: 72, evidenceAvailable: true },
    { name: "Risk and cannibalization", weight: 15, score: 55, evidenceAvailable: true }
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

const PORTFOLIO = [
    { name: "Core onboarding", customerValue: 90, strategicFit: 88, urgency: 80, effort: 5 },
    { name: "Analytics expansion", customerValue: 82, strategicFit: 78, urgency: 70, effort: 3 },
    { name: "New experimental offer", customerValue: 75, strategicFit: 65, urgency: 55, effort: 6 }
];
function allocateCapacity(items, capacity) {
    if (!Number.isFinite(capacity) || capacity < 0) throw new Error("Capacity must be non-negative.");
    const ranked = items.map(item => {
        if (!Number.isFinite(item.effort) || item.effort <= 0) throw new Error("Effort must be positive.");
        const score = 0.45 * item.customerValue + 0.35 * item.strategicFit + 0.20 * item.urgency;
        return { ...item, score, efficiency: score / item.effort };
    }).sort((a, b) => b.efficiency - a.efficiency);
    const selected = [];
    let remaining = capacity;
    for (const item of ranked) if (item.effort <= remaining) {
        selected.push({ name: item.name, priorityScore: Number(item.score.toFixed(2)), effort: item.effort });
        remaining -= item.effort;
    }
    return { selected, remaining };
}

function main() {
    const r = evaluate(FACTORS);
    console.log("=".repeat(72));
    console.log("DAY 111: PRODUCT PORTFOLIO MANAGEMENT");
    console.log("=".repeat(72));
    console.log("Weighted score :", r.weightedScore + "/100");
    console.log("Recommendation :", r.decision);
    console.log("Evidence gaps  :", r.missing.join(", ") || "None");
    console.log("Improvement gaps:", r.weak.join(", ") || "None");
    console.log("Critical gaps  :", r.critical.join(", ") || "None");

    console.log("\nPORTFOLIO CAPACITY EXAMPLE (capacity=8)");
    console.log(allocateCapacity(PORTFOLIO, 8));

    console.log("\nInspect individual factors and evidence before acting.");
}
if (require.main === module) {
    try { main(); } catch (error) { console.error("Assessment failed:", error.message); process.exitCode = 1; }
}
