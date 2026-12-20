"use strict";
/* Day 120: Product Leadership Mastery. Final integrated leadership review. */
const CAPABILITIES=[
 {name:"Strategy and portfolio stewardship",weight:20,score:85,evidenceAvailable:true},
 {name:"Customer and market understanding",weight:15,score:82,evidenceAvailable:true},
 {name:"Product delivery and execution",weight:15,score:78,evidenceAvailable:true},
 {name:"Data and decision science",weight:15,score:75,evidenceAvailable:true},
 {name:"Financial stewardship",weight:15,score:72,evidenceAvailable:true},
 {name:"Team leadership and influence",weight:10,score:80,evidenceAvailable:true},
 {name:"Responsible governance and risk",weight:10,score:78,evidenceAvailable:true}
];
function assessLeadership(items){
 if(!Array.isArray(items)||!items.length)throw new Error("At least one capability is required.");
 const names=new Set();
 for(const x of items){
  if(!x.name||!x.name.trim()||names.has(x.name))throw new Error("Capability names must be unique and non-empty.");
  names.add(x.name);
  if(!Number.isFinite(x.weight)||x.weight<=0)throw new Error("Weights must be positive finite numbers.");
  if(!Number.isFinite(x.score)||x.score<0||x.score>100)throw new Error("Scores must be between 0 and 100.");
  if(typeof x.evidenceAvailable!=="boolean")throw new Error("Evidence flag must be boolean.");
 }
 const weight=items.reduce((s,x)=>s+x.weight,0);
 const score=items.reduce((s,x)=>s+x.weight*x.score,0)/weight;
 const missing=items.filter(x=>!x.evidenceAvailable).map(x=>x.name);
 const development=items.filter(x=>x.score<70).map(x=>x.name);
 const critical=items.filter(x=>x.score<35).map(x=>x.name);
 const decision=missing.length||critical.length?"BLOCK":(score>=80&&!development.length?"READY FOR REVIEW":"DEVELOPMENT REQUIRED");
 return {score:Number(score.toFixed(2)),decision,missing,development,critical};
}
function main(){
 const r=assessLeadership(CAPABILITIES);
 console.log("=".repeat(76),"\nDAY 120: PRODUCT LEADERSHIP MASTERY\n"+"=".repeat(76));
 console.log("Integrated leadership score :",r.score+"/100");
 console.log("Assessment status           :",r.decision);
 console.log("Missing evidence             :",r.missing.join(", ")||"None");
 console.log("Development priorities       :",r.development.join(", ")||"None");
 console.log("Critical gaps                :",r.critical.join(", ")||"None");
 console.log("\nOperating cadence: weekly signals and risks; monthly outcomes and team health;");
 console.log("quarterly strategy and portfolio; annual vision, organization, and leadership development.");
 console.log("This is a reflection tool, not a credential or substitute for evidence.");
}
if(require.main===module){try{main();}catch(e){console.error("Review failed:",e.message);process.exitCode=1;}}
