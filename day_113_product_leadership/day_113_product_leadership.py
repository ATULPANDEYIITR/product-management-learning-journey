#!/usr/bin/env python3
"""Day 113: Product Leadership. Dependency-free product decision exercise."""
from dataclasses import dataclass
from math import isfinite
from typing import Iterable

@dataclass(frozen=True)
class Factor:
    name: str
    weight: float
    score: float
    evidence_available: bool

FACTORS = [
    Factor("Vision and strategic alignment",20.0,84.0,True),
    Factor("Coaching and capability growth",15.0,76.0,True),
    Factor("Delegation and ownership",15.0,72.0,True),
    Factor("Decision quality",20.0,80.0,True),
    Factor("Organizational influence",15.0,68.0,True),
    Factor("Team health and talent development",15.0,74.0,True)
]

def validate_factors(factors: Iterable[Factor]) -> list[Factor]:
    items=list(factors)
    if not items: raise ValueError("At least one factor is required.")
    names=set()
    for item in items:
        if not item.name or not item.name.strip() or item.name in names:
            raise ValueError("Factor names must be non-empty and unique.")
        names.add(item.name)
        if isinstance(item.weight,bool) or not isinstance(item.weight,(int,float)) or not isfinite(item.weight) or item.weight<=0:
            raise ValueError(f"Invalid weight for {item.name}.")
        if isinstance(item.score,bool) or not isinstance(item.score,(int,float)) or not isfinite(item.score) or not 0<=item.score<=100:
            raise ValueError(f"Invalid score for {item.name}.")
        if not isinstance(item.evidence_available,bool): raise ValueError("Evidence flag must be boolean.")
    return items

def evaluate(factors: Iterable[Factor]) -> dict:
    items=validate_factors(factors)
    weight_total=sum(x.weight for x in items)
    score=sum(x.score*x.weight for x in items)/weight_total
    missing=[x.name for x in items if not x.evidence_available]
    weak=[x.name for x in items if x.score<60]
    critical=[x.name for x in items if x.score<35]
    decision="BLOCK" if missing or critical else ("PROCEED" if score>=80 and not weak else "CONDITIONAL")
    return {"weighted_score":round(score,2),"decision":decision,
            "missing_evidence":missing,"improvement_gaps":weak,"critical_gaps":critical}


def main() -> None:
    r=evaluate(FACTORS)
    print("="*72)
    print("DAY 113: PRODUCT LEADERSHIP")
    print("="*72)
    print(f"Weighted score : {r['weighted_score']:.2f}/100")
    print("Recommendation :",r["decision"])
    print("Evidence gaps  :",", ".join(r["missing_evidence"]) or "None")
    print("Improvement gaps:",", ".join(r["improvement_gaps"]) or "None")
    print("Critical gaps  :",", ".join(r["critical_gaps"]) or "None")


    print("\nUse scenarios and evidence; do not treat estimates as guarantees.")

if __name__=="__main__": main()
