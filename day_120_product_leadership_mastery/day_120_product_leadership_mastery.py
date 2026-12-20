#!/usr/bin/env python3
"""Day 120: Product Leadership Mastery. Final integrated product leadership review."""
from dataclasses import dataclass
from math import isfinite
from typing import Iterable

@dataclass(frozen=True)
class Capability:
    name: str
    weight: float
    score: float
    evidence_available: bool

CAPABILITIES = [
 Factor("Strategy and portfolio stewardship",20.0,85.0,True),
 Factor("Customer and market understanding",15.0,82.0,True),
 Factor("Product delivery and execution",15.0,78.0,True),
 Factor("Data and decision science",15.0,75.0,True),
 Factor("Financial stewardship",15.0,72.0,True),
 Factor("Team leadership and influence",10.0,80.0,True),
 Factor("Responsible governance and risk",10.0,78.0,True)
]

def validate(items: Iterable[Capability]) -> list[Capability]:
    """Validate capability data before calculating a weighted maturity score."""
    values=list(items)
    if not values:
        raise ValueError("At least one capability is required.")
    names=set()
    for item in values:
        if not item.name or not item.name.strip() or item.name in names:
            raise ValueError("Capability names must be non-empty and unique.")
        names.add(item.name)
        if isinstance(item.weight,bool) or not isinstance(item.weight,(int,float)) or not isfinite(item.weight) or item.weight<=0:
            raise ValueError(f"Invalid weight for {item.name}.")
        if isinstance(item.score,bool) or not isinstance(item.score,(int,float)) or not isfinite(item.score) or not 0<=item.score<=100:
            raise ValueError(f"Invalid score for {item.name}.")
        if not isinstance(item.evidence_available,bool):
            raise ValueError("Evidence availability must be boolean.")
    return values

def assess_leadership(items: Iterable[Capability]) -> dict:
    """Return overall maturity, capability gaps, and an evidence-aware recommendation."""
    values=validate(items)
    total_weight=sum(x.weight for x in values)
    score=sum(x.weight*x.score for x in values)/total_weight
    missing=[x.name for x in values if not x.evidence_available]
    development=[x.name for x in values if x.score<70]
    critical=[x.name for x in values if x.score<35]
    decision="BLOCK" if missing or critical else ("READY FOR REVIEW" if score>=80 and not development else "DEVELOPMENT REQUIRED")
    return {"score":round(score,2),"decision":decision,"missing_evidence":missing,
            "development_priorities":development,"critical_gaps":critical}

def main() -> None:
    result=assess_leadership(CAPABILITIES)
    print("="*76)
    print("DAY 120: PRODUCT LEADERSHIP MASTERY")
    print("="*76)
    print(f"Integrated leadership score : {result['score']:.2f}/100")
    print("Assessment status           :",result["decision"])
    print("Missing evidence             :",", ".join(result["missing_evidence"]) or "None")
    print("Development priorities       :",", ".join(result["development_priorities"]) or "None")
    print("Critical gaps                :",", ".join(result["critical_gaps"]) or "None")
    print("\nSuggested operating cadence:")
    print("- Weekly: customer signals, delivery risks, and unresolved decisions.")
    print("- Monthly: product outcomes, financial measures, quality, and team health.")
    print("- Quarterly: strategy, portfolio allocation, roadmap outcomes, and risk.")
    print("- Annually: vision, organization design, leadership development, and investment horizons.")
    print("\nTreat this score as a structured reflection, not a credential or substitute for evidence.")

if __name__=="__main__":
    main()
