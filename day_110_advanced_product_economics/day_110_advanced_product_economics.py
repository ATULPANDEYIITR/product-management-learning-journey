#!/usr/bin/env python3
"""Day 110: Advanced Product Economics. Standard-library-only learning implementation."""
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
    Factor("Contribution margin quality", 20.0, 74.0, True),
    Factor("LTV and retention assumptions", 20.0, 82.0, True),
    Factor("CAC payback", 15.0, 70.0, True),
    Factor("Churn and expansion quality", 15.0, 65.0, True),
    Factor("Cost visibility", 15.0, 72.0, True),
    Factor("Pricing sensitivity", 15.0, 60.0, True)
]

def validate_factors(factors: Iterable[Factor]) -> list[Factor]:
    """Validate the complete factor set before making a recommendation."""
    items = list(factors)
    if not items:
        raise ValueError("At least one factor is required.")
    names = set()
    for item in items:
        if not item.name or not item.name.strip():
            raise ValueError("Factor names cannot be blank.")
        if item.name in names:
            raise ValueError(f"Duplicate factor: {item.name}")
        names.add(item.name)
        if isinstance(item.weight, bool) or not isinstance(item.weight, (int, float)) or not isfinite(item.weight) or item.weight <= 0:
            raise ValueError(f"Invalid weight for {item.name}.")
        if isinstance(item.score, bool) or not isinstance(item.score, (int, float)) or not isfinite(item.score) or not 0 <= item.score <= 100:
            raise ValueError(f"Invalid score for {item.name}.")
        if not isinstance(item.evidence_available, bool):
            raise ValueError(f"Invalid evidence flag for {item.name}.")
    return items

def evaluate(factors: Iterable[Factor]) -> dict:
    """Calculate weighted score, evidence gaps, and conservative decision."""
    items = validate_factors(factors)
    total_weight = sum(item.weight for item in items)
    score = sum(item.score * item.weight for item in items) / total_weight
    missing = [item.name for item in items if not item.evidence_available]
    weak = [item.name for item in items if item.score < 60]
    critical = [item.name for item in items if item.score < 35]
    decision = "BLOCK" if missing or critical else ("PROCEED" if score >= 80 and not weak else "CONDITIONAL")
    return {"weighted_score": round(score, 2), "decision": decision,
            "missing_evidence": missing, "improvement_gaps": weak, "critical_gaps": critical}


def unit_economics(arpu: float, variable_cost: float, cac: float, monthly_churn: float) -> dict:
    """Calculate simplified subscription economics from monthly assumptions."""
    values = (arpu, variable_cost, cac, monthly_churn)
    if any(isinstance(v, bool) or not isinstance(v, (int, float)) or not isfinite(v) for v in values):
        raise ValueError("Inputs must be finite numbers.")
    if arpu <= 0 or variable_cost < 0 or cac < 0 or not 0 < monthly_churn <= 1:
        raise ValueError("ARPU must be positive, costs non-negative, churn in (0, 1].")
    contribution = arpu - variable_cost
    if contribution <= 0:
        raise ValueError("Contribution must be positive for this LTV model.")
    ltv = contribution / monthly_churn
    return {"contribution": contribution, "gross_margin_pct": 100 * contribution / arpu,
            "ltv": ltv, "ltv_to_cac": ltv / cac if cac else float("inf"),
            "cac_payback_months": cac / contribution}

def main() -> None:
    result = evaluate(FACTORS)
    print("=" * 72)
    print("DAY 110: ADVANCED PRODUCT ECONOMICS")
    print("=" * 72)
    print(f"Weighted score : {result['weighted_score']:.2f}/100")
    print(f"Recommendation : {result['decision']}")
    print("Evidence gaps  :", ", ".join(result["missing_evidence"]) or "None")
    print("Improvement gaps:", ", ".join(result["improvement_gaps"]) or "None")
    print("Critical gaps  :", ", ".join(result["critical_gaps"]) or "None")
    print("\nUNIT ECONOMICS (monthly, one currency unit)")
    for key, value in unit_economics(120, 30, 240, 0.05).items():
        print(f"{key:22s}: {value:.2f}")


    print("\nInspect individual factors and evidence before acting.")

if __name__ == "__main__":
    main()
