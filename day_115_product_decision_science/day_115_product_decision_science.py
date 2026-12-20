#!/usr/bin/env python3
"""Day 115: Product Decision Science. Dependency-free product decision exercise."""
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
    Factor("Decision framing",15.0,80.0,True),
    Factor("Alternative design",15.0,72.0,True),
    Factor("Probability calibration",20.0,68.0,True),
    Factor("Expected-value analysis",20.0,78.0,True),
    Factor("Uncertainty and sensitivity",15.0,64.0,True),
    Factor("Decision feedback and learning",15.0,72.0,True)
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


def expected_net_value(outcomes: list[dict], upfront_cost: float) -> float:
    """Expected net value for mutually exclusive outcomes."""
    if not isfinite(upfront_cost) or upfront_cost < 0 or not outcomes:
        raise ValueError("Provide outcomes and a non-negative finite upfront cost.")
    probability_total = 0.0
    value = -upfront_cost
    for outcome in outcomes:
        probability = outcome["probability"]
        payoff = outcome["payoff"]
        if not isfinite(probability) or not 0 <= probability <= 1 or not isfinite(payoff):
            raise ValueError("Probabilities must be in [0, 1] and payoffs finite.")
        probability_total += probability
        value += probability * payoff
    if abs(probability_total - 1.0) > 1e-9:
        raise ValueError("Outcome probabilities must sum to 1.")
    return value

def main() -> None:
    r=evaluate(FACTORS)
    print("="*72)
    print("DAY 115: PRODUCT DECISION SCIENCE")
    print("="*72)
    print(f"Weighted score : {r['weighted_score']:.2f}/100")
    print("Recommendation :",r["decision"])
    print("Evidence gaps  :",", ".join(r["missing_evidence"]) or "None")
    print("Improvement gaps:",", ".join(r["improvement_gaps"]) or "None")
    print("Critical gaps  :",", ".join(r["critical_gaps"]) or "None")

    alternatives={"LIMITED PILOT":[{"probability":0.65,"payoff":180000},{"probability":0.35,"payoff":20000}],"FULL REDESIGN":[{"probability":0.45,"payoff":420000},{"probability":0.55,"payoff":-80000}]}
    print("\nEXPECTED NET VALUE (illustrative)")
    for name, outcomes in alternatives.items():
        print(f"{name}: {expected_net_value(outcomes, upfront_cost=50000):,.2f}")

    print("\nUse scenarios and evidence; do not treat estimates as guarantees.")

if __name__=="__main__": main()
