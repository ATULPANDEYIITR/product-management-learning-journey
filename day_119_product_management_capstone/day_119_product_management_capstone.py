#!/usr/bin/env python3
"""Day 119: Product Management Capstone. Standard-library-only product exercise."""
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
 Factor("Vision and strategy",15.0,85.0,True),
 Factor("Discovery and customer evidence",15.0,82.0,True),
 Factor("Business model and economics",15.0,78.0,True),
 Factor("Experience and requirements",10.0,80.0,True),
 Factor("Roadmap and execution",15.0,75.0,True),
 Factor("Analytics and growth",15.0,72.0,True),
 Factor("GTM and adoption",10.0,74.0,True),
 Factor("Governance and leadership",5.0,76.0,True)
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


def main():
    r=evaluate(FACTORS)
    print("="*72); print("DAY 119: PRODUCT MANAGEMENT CAPSTONE"); print("="*72)
    print(f"Weighted score : {r['score']:.2f}/100")
    print("Recommendation :",r["decision"])
    print("Evidence gaps  :",", ".join(r["missing"]) or "None")
    print("Improvement gaps:",", ".join(r["weak"]) or "None")
    print("Critical gaps  :",", ".join(r["critical"]) or "None")
    print("\nReview the underlying evidence and assumptions before making a decision.")

if __name__=="__main__": main()
