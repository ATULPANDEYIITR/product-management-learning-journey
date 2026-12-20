#!/usr/bin/env python3
"""Day 117: Product Failure Analysis. Standard-library-only product exercise."""
from dataclasses import dataclass
from math import isfinite
from typing import Iterable

@dataclass(frozen=True)
class Factor:
    name: str
    weight: float
    score: float
    evidence_available: bool

FACTORS=[
 Factor("Problem framing",15.0,80.0,True),
 Factor("Evidence and timeline quality",20.0,75.0,True),
 Factor("Root-cause depth",20.0,68.0,True),
 Factor("Customer and business impact",15.0,82.0,True),
 Factor("Corrective action ownership",15.0,70.0,True),
 Factor("Learning verification",15.0,60.0,True)
]

def validate_factors(factors: Iterable[Factor]) -> list[Factor]:
    items=list(factors)
    if not items: raise ValueError("At least one factor is required.")
    names=set()
    for x in items:
        if not x.name or not x.name.strip() or x.name in names: raise ValueError("Factor names must be unique and non-empty.")
        names.add(x.name)
        if isinstance(x.weight,bool) or not isinstance(x.weight,(int,float)) or not isfinite(x.weight) or x.weight<=0: raise ValueError(f"Invalid weight: {x.name}")
        if isinstance(x.score,bool) or not isinstance(x.score,(int,float)) or not isfinite(x.score) or not 0<=x.score<=100: raise ValueError(f"Invalid score: {x.name}")
        if not isinstance(x.evidence_available,bool): raise ValueError("Evidence flag must be boolean.")
    return items

def evaluate(factors: Iterable[Factor]) -> dict:
    items=validate_factors(factors); weights=sum(x.weight for x in items)
    score=sum(x.score*x.weight for x in items)/weights
    missing=[x.name for x in items if not x.evidence_available]
    weak=[x.name for x in items if x.score<60]; critical=[x.name for x in items if x.score<35]
    decision="BLOCK" if missing or critical else ("PROCEED" if score>=80 and not weak else "CONDITIONAL")
    return {"score":round(score,2),"decision":decision,"missing":missing,"weak":weak,"critical":critical}


ACTIONS = [
    {"name":"Improve onboarding guidance","severity":7,"likelihood":8,"recurrence":6},
    {"name":"Add product-event validation","severity":8,"likelihood":6,"recurrence":7},
    {"name":"Clarify pilot readiness gate","severity":9,"likelihood":5,"recurrence":5},
]
def prioritize_actions(actions: list[dict]) -> list[dict]:
    """Rank corrective actions using a transparent illustrative risk-priority score."""
    ranked=[]
    for action in actions:
        parts=(action["severity"],action["likelihood"],action["recurrence"])
        if any(not isinstance(v,int) or not 1<=v<=10 for v in parts):
            raise ValueError("Severity, likelihood, and recurrence must be integers from 1 to 10.")
        ranked.append({**action,"priority":parts[0]*parts[1]*parts[2]})
    return sorted(ranked,key=lambda x:x["priority"],reverse=True)

def main():
    r=evaluate(FACTORS)
    print("="*72); print("DAY 117: PRODUCT FAILURE ANALYSIS"); print("="*72)
    print(f"Weighted score : {r['score']:.2f}/100")
    print("Recommendation :",r["decision"])
    print("Evidence gaps  :",", ".join(r["missing"]) or "None")
    print("Improvement gaps:",", ".join(r["weak"]) or "None")
    print("Critical gaps  :",", ".join(r["critical"]) or "None")
    print("\nCORRECTIVE ACTION PRIORITY (illustrative)")
    for item in prioritize_actions(ACTIONS): print(f"{item['name']}: {item['priority']}")
    print("\nReview the underlying evidence and assumptions before making a decision.")

if __name__=="__main__": main()
