#!/usr/bin/env python3
"""Day 118: End-to-End Product Case Study. Standard-library-only product exercise."""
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
 Factor("Discovery evidence",15.0,82.0,True),
 Factor("Problem validation",15.0,78.0,True),
 Factor("Target segment and value proposition",10.0,80.0,True),
 Factor("Solution design and PRD",15.0,75.0,True),
 Factor("Prioritization and roadmap",15.0,72.0,True),
 Factor("Analytics and success measures",15.0,70.0,True),
 Factor("GTM and launch readiness",10.0,68.0,True),
 Factor("Governance and risk",5.0,75.0,True)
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


BACKLOG = [
    {"name":"Secure supplier invitation","reach":90,"impact":2.0,"confidence":0.8,"effort":3.0},
    {"name":"Purchase-order status timeline","reach":80,"impact":2.0,"confidence":0.85,"effort":5.0},
    {"name":"Supplier analytics report","reach":60,"impact":1.5,"confidence":0.7,"effort":4.0},
    {"name":"Collaboration notes","reach":50,"impact":1.2,"confidence":0.7,"effort":2.0},
]
def rice_score(item: dict) -> float:
    """RICE = reach × impact × confidence ÷ effort."""
    reach,impact,confidence,effort=(item[k] for k in ("reach","impact","confidence","effort"))
    if not all(isfinite(v) for v in (reach,impact,confidence,effort)) or reach<0 or impact<0 or not 0<=confidence<=1 or effort<=0:
        raise ValueError("Invalid RICE inputs.")
    return reach*impact*confidence/effort

def main():
    r=evaluate(FACTORS)
    print("="*72); print("DAY 118: END-TO-END PRODUCT CASE STUDY"); print("="*72)
    print(f"Weighted score : {r['score']:.2f}/100")
    print("Recommendation :",r["decision"])
    print("Evidence gaps  :",", ".join(r["missing"]) or "None")
    print("Improvement gaps:",", ".join(r["weak"]) or "None")
    print("Critical gaps  :",", ".join(r["critical"]) or "None")
    print("\nVENDORFLOW MVP BACKLOG: RICE RANKING")
    for item in sorted(BACKLOG,key=rice_score,reverse=True): print(f"{item['name']}: {rice_score(item):.2f}")
    print("\nReview the underlying evidence and assumptions before making a decision.")

if __name__=="__main__": main()
