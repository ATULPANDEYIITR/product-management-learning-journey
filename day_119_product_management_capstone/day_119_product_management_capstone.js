"use strict";
/* Day 119: Product Management Capstone. Dependency-free Node.js product exercise. */
const FACTORS=[
 {name:"Vision and strategy",weight:15,score:85,evidenceAvailable:true},
 {name:"Discovery and customer evidence",weight:15,score:82,evidenceAvailable:true},
 {name:"Business model and economics",weight:15,score:78,evidenceAvailable:true},
 {name:"Experience and requirements",weight:10,score:80,evidenceAvailable:true},
 {name:"Roadmap and execution",weight:15,score:75,evidenceAvailable:true},
 {name:"Analytics and growth",weight:15,score:72,evidenceAvailable:true},
 {name:"GTM and adoption",weight:10,score:74,evidenceAvailable:true},
 {name:"Governance and leadership",weight:5,score:76,evidenceAvailable:true}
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

function main(){
 const r=evaluate(FACTORS);
 console.log("=".repeat(72),"\nDAY 119: PRODUCT MANAGEMENT CAPSTONE\n"+"=".repeat(72));
 console.log("Weighted score :",r.score+"/100");
 console.log("Recommendation :",r.decision);
 console.log("Evidence gaps  :",r.missing.join(", ")||"None");
 console.log("Improvement gaps:",r.weak.join(", ")||"None");
 console.log("Critical gaps  :",r.critical.join(", ")||"None");
 console.log("\nReview evidence and assumptions before making a decision.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
