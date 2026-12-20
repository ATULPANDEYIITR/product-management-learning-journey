#!/usr/bin/env python3
"""Day 111: Product Portfolio Management. Standard-library-only learning implementation."""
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
    Factor("Strategic alignment", 20.0, 85.0, True),
    Factor("Customer and market value", 15.0, 80.0, True),
    Factor("Financial contribution", 20.0, 75.0, True),
    Factor("Execution feasibility", 15.0, 68.0, True),
    Factor("Portfolio balance", 15.0, 72.0, True),
    Factor("Risk and cannibalization", 15.0, 55.0, True)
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


PORTFOLIO = [
    {"name": "Core onboarding", "customer_value": 90, "strategic_fit": 88, "urgency": 80, "effort": 5},
    {"name": "Analytics expansion", "customer_value": 82, "strategic_fit": 78, "urgency": 70, "effort": 3},
    {"name": "New experimental offer", "customer_value": 75, "strategic_fit": 65, "urgency": 55, "effort": 6},
]

def allocate_capacity(candidates: list[dict], capacity: float) -> tuple[list[dict], float]:
    """Rank initiatives by weighted value per effort while respecting capacity."""
    if not isfinite(capacity) or capacity < 0:
        raise ValueError("Capacity must be finite and non-negative.")
    ranked = []
    for item in candidates:
        effort = item["effort"]
        if not isfinite(effort) or effort <= 0:
            raise ValueError("Effort must be positive and finite.")
        score = 0.45 * item["customer_value"] + 0.35 * item["strategic_fit"] + 0.20 * item["urgency"]
        ranked.append((score / effort, item, score))
    ranked.sort(key=lambda row: row[0], reverse=True)
    selected, remaining = [], capacity
    for _, item, score in ranked:
        if item["effort"] <= remaining:
            selected.append({"name": item["name"], "priority_score": round(score, 2), "effort": item["effort"]})
            remaining -= item["effort"]
    return selected, remaining

def main() -> None:
    result = evaluate(FACTORS)
    print("=" * 72)
    print("DAY 111: PRODUCT PORTFOLIO MANAGEMENT")
    print("=" * 72)
    print(f"Weighted score : {result['weighted_score']:.2f}/100")
    print(f"Recommendation : {result['decision']}")
    print("Evidence gaps  :", ", ".join(result["missing_evidence"]) or "None")
    print("Improvement gaps:", ", ".join(result["improvement_gaps"]) or "None")
    print("Critical gaps  :", ", ".join(result["critical_gaps"]) or "None")

    print("\nPORTFOLIO CAPACITY EXAMPLE (capacity=8)")
    selected, remaining = allocate_capacity(PORTFOLIO, 8)
    for item in selected:
        print(f"{item['name']}: score={item['priority_score']}, effort={item['effort']}")
    print(f"Unused capacity: {remaining}")

    print("\nInspect individual factors and evidence before acting.")

if __name__ == "__main__":
    main()
