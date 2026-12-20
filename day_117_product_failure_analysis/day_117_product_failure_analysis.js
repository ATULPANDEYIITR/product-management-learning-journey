"use strict";
/* Day 117: Product Failure Analysis. Dependency-free Node.js product exercise. */
const FACTORS=[
 {name:"Problem framing",weight:15,score:80,evidenceAvailable:true},
 {name:"Evidence and timeline quality",weight:20,score:75,evidenceAvailable:true},
 {name:"Root-cause depth",weight:20,score:68,evidenceAvailable:true},
 {name:"Customer and business impact",weight:15,score:82,evidenceAvailable:true},
 {name:"Corrective action ownership",weight:15,score:70,evidenceAvailable:true},
 {name:"Learning verification",weight:15,score:60,evidenceAvailable:true}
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
const ACTIONS=[{name:"Improve onboarding guidance",severity:7,likelihood:8,recurrence:6},{name:"Add product-event validation",severity:8,likelihood:6,recurrence:7},{name:"Clarify pilot readiness gate",severity:9,likelihood:5,recurrence:5}];
function prioritizeActions(items){
 return items.map(x=>{
  for(const k of ["severity","likelihood","recurrence"]) if(!Number.isInteger(x[k])||x[k]<1||x[k]>10) throw new Error("Risk factors must be integers from 1 to 10.");
  return {...x,priority:x.severity*x.likelihood*x.recurrence};
 }).sort((a,b)=>b.priority-a.priority);
}
function main(){
 const r=evaluate(FACTORS);
 console.log("=".repeat(72),"\nDAY 117: PRODUCT FAILURE ANALYSIS\n"+"=".repeat(72));
 console.log("Weighted score :",r.score+"/100");
 console.log("Recommendation :",r.decision);
 console.log("Evidence gaps  :",r.missing.join(", ")||"None");
 console.log("Improvement gaps:",r.weak.join(", ")||"None");
 console.log("Critical gaps  :",r.critical.join(", ")||"None");
    console.log("\nCORRECTIVE ACTION PRIORITY (illustrative)");
    for(const x of prioritizeActions(ACTIONS)) console.log(x.name,x.priority);
 console.log("\nReview evidence and assumptions before making a decision.");
}
if(require.main===module){try{main();}catch(e){console.error("Assessment failed:",e.message);process.exitCode=1;}}
