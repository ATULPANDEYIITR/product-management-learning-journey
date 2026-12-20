"use strict";
/* Day 118: End-to-End Product Case Study. Dependency-free Node.js product exercise. */
const FACTORS=[
 {name:"Discovery evidence",weight:15,score:82,evidenceAvailable:true},
 {name:"Problem validation",weight:15,score:78,evidenceAvailable:true},
 {name:"Target segment and value proposition",weight:10,score:80,evidenceAvailable:true},
 {name:"Solution design and PRD",weight:15,score:75,evidenceAvailable:true},
 {name:"Prioritization and roadmap",weight:15,score:72,evidenceAvailable:true},
 {name:"Analytics and success measures",weight:15,score:70,evidenceAvailable:true},
 {name:"GTM and launch readiness",weight:10,score:68,evidenceAvailable:true},
 {name:"Governance and risk",weight:5,score:75,evidenceAvailable:true}
];
function evaluate(items){
 if(!Array.isArray(items)||!items.length)throw new Error("At least one factor is required.");
 const names=new Set();
 for(const x of items){
  if(!x.name||!x.name.trim()||names.has(x.name))throw new Error("Factor names must be unique.");
  names.add(x.name);
  if(!Number.isFinite(x.weight)||x.weight<=0)throw new Error("Invalid weight.");
  if(!Number.isFinite(x.score)||x.score<0||x.score>100)throw new Error("Invalid score.");
  if(typeof x.evidenceAvailable!=="boolean")throw new Error("Evidence flag must be boolean.");
 }
 const sum=items.reduce((s,x)=>s+x.weight,0),score=items.reduce((s,x)=>s+x.score*x.weight,0)/sum;
 const missing=items.filter(x=>!x.evidenceAvailable).map(x=>x.name);
 const weak=items.filter(x=>x.score<60).map(x=>x.name),critical=items.filter(x=>x.score<35).map(x=>x.name);
 const decision=missing.length||critical.length?"BLOCK":(score>=80&&!weak.length?"PROCEED":"CONDITIONAL");
 return {score:Number(score.toFixed(2)),decision,missing,weak,critical};
}
const BACKLOG=[{name:"Secure supplier invitation",reach:90,impact:2,confidence:0.8,effort:3},{name:"Purchase-order status timeline",reach:80,impact:2,confidence:0.85,effort:5},{name:"Supplier analytics report",reach:60,impact:1.5,confidence:0.7,effort:4},{name:"Collaboration notes",reach:50,impact:1.2,confidence:0.7,effort:2}];
function riceScore(x){
 if(![x.reach,x.impact,x.confidence,x.effort].every(Number.isFinite)||x.reach<0||x.impact<0||x.confidence<0||x.confidence>1||x.effort<=0) throw new Error("Invalid RICE inputs.");
 return x.reach*x.impact*x.confidence/x.effort;
}
function main(){
 const r=evaluate(FACTORS);
 console.log("=".repeat(72),"\nDAY 118: END-TO-END PRODUCT CASE STUDY\n"+"=".repeat(72));
 console.log("Weighted score :",r.score+"/100");
 console.log("Recommendation :",r.decision);
 console.log("Evidence gaps  :",r.missing.join(", ")||"None");
 console.log("Improvement gaps:",r.weak.join(", ")||"None");
 console.log("Critical gaps  :",r.critical.join(", ")||"None");
    console.log("\nVENDORFLOW MVP BACKLOG: RICE RANKING");
    for(const x of [...BACKLOG].sort((a,b)=>riceScore(b)-riceScore(a))) console.log(x.name,riceScore(x).toFixed(2));
 console.log("\nReview evidence and assumptions before making a decision.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
