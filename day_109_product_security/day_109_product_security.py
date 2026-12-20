#!/usr/bin/env python3
"""Day 109: Product Security. Standard-library-only learning implementation."""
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
    Factor("Secure architecture", 20.0, 82.0, True),
    Factor("Privacy by design", 15.0, 76.0, True),
    Factor("Secure development lifecycle", 20.0, 70.0, True),
    Factor("Security testing", 15.0, 64.0, True),
    Factor("Dependency and supply-chain security", 15.0, 60.0, True),
    Factor("Incident response", 15.0, 73.0, True)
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


def main() -> None:
    result = evaluate(FACTORS)
    print("=" * 72)
    print("DAY 109: PRODUCT SECURITY")
    print("=" * 72)
    print(f"Weighted score : {result['weighted_score']:.2f}/100")
    print(f"Recommendation : {result['decision']}")
    print("Evidence gaps  :", ", ".join(result["missing_evidence"]) or "None")
    print("Improvement gaps:", ", ".join(result["improvement_gaps"]) or "None")
    print("Critical gaps  :", ", ".join(result["critical_gaps"]) or "None")


    print("\nInspect individual factors and evidence before acting.")

if __name__ == "__main__":
    main()
