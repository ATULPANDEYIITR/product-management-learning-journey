"use strict";
/* Day 114: Executive Product Management. Dependency-free Node.js product decision exercise. */
const FACTORS=[
 {name:"Strategic narrative",weight:20,score:85,evidenceAvailable:true},
 {name:"Investment case quality",weight:20,score:78,evidenceAvailable:true},
 {name:"Portfolio and capital allocation",weight:15,score:72,evidenceAvailable:true},
 {name:"Executive and board reporting",weight:15,score:75,evidenceAvailable:true},
 {name:"Risk and governance",weight:15,score:68,evidenceAvailable:true},
 {name:"Outcome accountability",weight:15,score:80,evidenceAvailable:true}
];
function evaluate(items) {
    if(!Array.isArray(items)||!items.length) throw new Error("At least one factor is required.");
    const names=new Set();
    for(const x of items) {
        if(!x.name||!x.name.trim()||names.has(x.name)) throw new Error("Factor names must be unique.");
        names.add(x.name);
        if(!Number.isFinite(x.weight)||x.weight<=0) throw new Error("Invalid weight.");
        if(!Number.isFinite(x.score)||x.score<0||x.score>100) throw new Error("Invalid score.");
        if(typeof x.evidenceAvailable!=="boolean") throw new Error("Evidence flag must be boolean.");
    }
    const total=items.reduce((s,x)=>s+x.weight,0);
    const score=items.reduce((s,x)=>s+x.score*x.weight,0)/total;
    const missing=items.filter(x=>!x.evidenceAvailable).map(x=>x.name);
    const weak=items.filter(x=>x.score<60).map(x=>x.name);
    const critical=items.filter(x=>x.score<35).map(x=>x.name);
    const decision=missing.length||critical.length?"BLOCK":(score>=80&&!weak.length?"PROCEED":"CONDITIONAL");
    return {score:Number(score.toFixed(2)),decision,missing,weak,critical};
}

function calculateNpv(initialInvestment, cashFlows, rate) {
    if (![initialInvestment, rate, ...cashFlows].every(Number.isFinite) ||
        initialInvestment < 0 || rate <= -1) throw new Error("Invalid NPV inputs.");
    return -initialInvestment + cashFlows.reduce(
        (sum, flow, index) => sum + flow / ((1 + rate) ** (index + 1)), 0);
}

function main() {
    const r=evaluate(FACTORS);
    console.log("=".repeat(72),"\nDAY 114: EXECUTIVE PRODUCT MANAGEMENT\n"+"=".repeat(72));
    console.log("Weighted score :",r.score+"/100");
    console.log("Recommendation :",r.decision);
    console.log("Evidence gaps  :",r.missing.join(", ")||"None");
    console.log("Improvement gaps:",r.weak.join(", ")||"None");
    console.log("Critical gaps  :",r.critical.join(", ")||"None");
    console.log("\nNPV ILLUSTRATION (currency units)");
    console.log("NPV:",calculateNpv(250000,[100000,120000,140000],0.12).toFixed(2));


    console.log("\nUse scenarios and evidence; estimates are not guarantees.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
