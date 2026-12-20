"use strict";
/* Day 116: Advanced Product Strategy. Dependency-free Node.js product exercise. */
const FACTORS=[
 {name:"Distinctive customer value",weight:20,score:82,evidenceAvailable:true},
 {name:"Network effects",weight:15,score:72,evidenceAvailable:true},
 {name:"Switching costs and retention",weight:15,score:70,evidenceAvailable:true},
 {name:"Data and learning advantage",weight:15,score:68,evidenceAvailable:true},
 {name:"Ecosystem and platform leverage",weight:15,score:75,evidenceAvailable:true},
 {name:"Strategic adaptability",weight:20,score:80,evidenceAvailable:true}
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
 console.log("=".repeat(72),"\nDAY 116: ADVANCED PRODUCT STRATEGY\n"+"=".repeat(72));
 console.log("Weighted score :",r.score+"/100");
 console.log("Recommendation :",r.decision);
 console.log("Evidence gaps  :",r.missing.join(", ")||"None");
 console.log("Improvement gaps:",r.weak.join(", ")||"None");
 console.log("Critical gaps  :",r.critical.join(", ")||"None");
 console.log("\nReview evidence and assumptions before making a decision.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
