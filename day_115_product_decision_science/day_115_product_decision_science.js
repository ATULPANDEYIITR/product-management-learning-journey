"use strict";
/* Day 115: Product Decision Science. Dependency-free Node.js product decision exercise. */
const FACTORS=[
 {name:"Decision framing",weight:15,score:80,evidenceAvailable:true},
 {name:"Alternative design",weight:15,score:72,evidenceAvailable:true},
 {name:"Probability calibration",weight:20,score:68,evidenceAvailable:true},
 {name:"Expected-value analysis",weight:20,score:78,evidenceAvailable:true},
 {name:"Uncertainty and sensitivity",weight:15,score:64,evidenceAvailable:true},
 {name:"Decision feedback and learning",weight:15,score:72,evidenceAvailable:true}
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

function expectedNetValue(outcomes, upfrontCost) {
    if (!Array.isArray(outcomes) || outcomes.length === 0 ||
        !Number.isFinite(upfrontCost) || upfrontCost < 0) throw new Error("Invalid decision inputs.");
    const probabilityTotal = outcomes.reduce((sum, item) => sum + item.probability, 0);
    if (outcomes.some(x => !Number.isFinite(x.probability) || x.probability < 0 ||
        x.probability > 1 || !Number.isFinite(x.payoff)) ||
        Math.abs(probabilityTotal - 1) > 1e-9) throw new Error("Probabilities must be valid and sum to one.");
    return outcomes.reduce((sum, x) => sum + x.probability * x.payoff, -upfrontCost);
}

function main() {
    const r=evaluate(FACTORS);
    console.log("=".repeat(72),"\nDAY 115: PRODUCT DECISION SCIENCE\n"+"=".repeat(72));
    console.log("Weighted score :",r.score+"/100");
    console.log("Recommendation :",r.decision);
    console.log("Evidence gaps  :",r.missing.join(", ")||"None");
    console.log("Improvement gaps:",r.weak.join(", ")||"None");
    console.log("Critical gaps  :",r.critical.join(", ")||"None");

    console.log("\nEXPECTED NET VALUE (illustrative)");
    const alternatives={"LIMITED PILOT":[{probability:0.65,payoff:180000},{probability:0.35,payoff:20000}],"FULL REDESIGN":[{probability:0.45,payoff:420000},{probability:0.55,payoff:-80000}]};
    for(const [name,outcomes] of Object.entries(alternatives)) console.log(name,expectedNetValue(outcomes,50000).toFixed(2));

    console.log("\nUse scenarios and evidence; estimates are not guarantees.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
