"use strict";
/* Day 112: Product Operations. Dependency-free Node.js product decision exercise. */
const FACTORS=[
 {name:"Operating processes",weight:20,score:82,evidenceAvailable:true},
 {name:"Tooling and workflow integration",weight:15,score:78,evidenceAvailable:true},
 {name:"Governance and decision rights",weight:20,score:76,evidenceAvailable:true},
 {name:"Product insights",weight:15,score:68,evidenceAvailable:true},
 {name:"Documentation quality",weight:15,score:72,evidenceAvailable:true},
 {name:"Adoption and continuous improvement",weight:15,score:64,evidenceAvailable:true}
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

function main() {
    const r=evaluate(FACTORS);
    console.log("=".repeat(72),"\nDAY 112: PRODUCT OPERATIONS\n"+"=".repeat(72));
    console.log("Weighted score :",r.score+"/100");
    console.log("Recommendation :",r.decision);
    console.log("Evidence gaps  :",r.missing.join(", ")||"None");
    console.log("Improvement gaps:",r.weak.join(", ")||"None");
    console.log("Critical gaps  :",r.critical.join(", ")||"None");


    console.log("\nUse scenarios and evidence; estimates are not guarantees.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
