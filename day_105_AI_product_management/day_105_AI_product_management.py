#!/usr/bin/env python3
"""
AI Product Management: ML Product Readiness Assessment

Evaluates AI product readiness across:
- Data quality and sufficiency
- Model performance
- Model limitations and drift
- Operational performance
- Fairness
- Privacy, monitoring, and rollback readiness

Input: One comma-separated line containing 11 values.
"""

import sys
from dataclasses import dataclass
from typing import List


@dataclass
class AssessmentInput:
    data_rows: int
    missing_rate: float
    label_coverage: float
    baseline_auc: float
    candidate_auc: float
    drift_score: float
    latency_ms: float
    fairness_gap: float
    monitoring_enabled: bool
    privacy_approved: bool
    rollback_enabled: bool


@dataclass
class AssessmentResult:
    checks: List[tuple]
    score: int
    decision: str
    recommendations: List[str]


def parse_bool(value: str) -> bool:
    normalized = value.strip().lower()

    if normalized in ("true", "1", "yes"):
        return True
    if normalized in ("false", "0", "no"):
        return False

    raise ValueError(f"Invalid boolean value: {value}")


def validate(data: AssessmentInput) -> None:
    if data.data_rows < 0:
        raise ValueError("Data rows cannot be negative.")

    rates = [
        data.missing_rate,
        data.label_coverage,
        data.baseline_auc,
        data.candidate_auc,
        data.drift_score,
        data.fairness_gap,
    ]

    if any(not 0 <= value <= 1 for value in rates):
        raise ValueError("Rates and scores must be between 0 and 1.")

    if data.latency_ms < 0:
        raise ValueError("Latency cannot be negative.")


def assess(data: AssessmentInput) -> AssessmentResult:
    validate(data)

    checks = [
        ("Data volume", data.data_rows >= 1000,
         "Collect at least 1,000 representative records."),

        ("Data completeness", data.missing_rate <= 0.10,
         "Reduce missing data to 10% or less."),

        ("Label coverage", data.label_coverage >= 0.80,
         "Improve labeled-data coverage to at least 80%."),

        ("Model performance", data.candidate_auc >= 0.75,
         "Improve candidate model AUC to at least 0.75."),

        ("Baseline comparison", data.candidate_auc >= data.baseline_auc,
         "Investigate why the candidate underperforms the baseline."),

        ("Data drift", data.drift_score <= 0.15,
         "Investigate and mitigate data drift."),

        ("Inference latency", data.latency_ms <= 500,
         "Optimize inference to meet the 500 ms latency target."),

        ("Fairness", data.fairness_gap <= 0.10,
         "Investigate subgroup performance disparities."),

        ("Monitoring", data.monitoring_enabled,
         "Implement production monitoring."),

        ("Privacy approval", data.privacy_approved,
         "Complete privacy and data protection review."),

        ("Rollback readiness", data.rollback_enabled,
         "Implement and test model rollback procedures."),
    ]

    passed = sum(1 for _, status, _ in checks if status)
    recommendations = [
        recommendation
        for _, status, recommendation in checks
        if not status
    ]

    critical_ready = (
        data.candidate_auc >= 0.75
        and data.privacy_approved
        and data.monitoring_enabled
        and data.rollback_enabled
    )

    if passed >= 9 and critical_ready:
        decision = "READY_FOR_CONTROLLED_RELEASE"
    elif passed >= 6:
        decision = "CONDITIONAL_RELEASE"
    else:
        decision = "NOT_READY"

    return AssessmentResult(
        checks=checks,
        score=passed,
        decision=decision,
        recommendations=recommendations,
    )


def parse_input(line: str) -> AssessmentInput:
    values = [item.strip() for item in line.split(",")]

    if len(values) != 11:
        raise ValueError("Exactly 11 comma-separated values are required.")

    return AssessmentInput(
        data_rows=int(values[0]),
        missing_rate=float(values[1]),
        label_coverage=float(values[2]),
        baseline_auc=float(values[3]),
        candidate_auc=float(values[4]),
        drift_score=float(values[5]),
        latency_ms=float(values[6]),
        fairness_gap=float(values[7]),
        monitoring_enabled=parse_bool(values[8]),
        privacy_approved=parse_bool(values[9]),
        rollback_enabled=parse_bool(values[10]),
    )


def main() -> int:
    print("AI PRODUCT MANAGEMENT - ML READINESS ASSESSMENT")
    print("-" * 55)

    print(
        "Enter 11 comma-separated values:\n"
        "data_rows,missing_rate,label_coverage,baseline_auc,"
        "candidate_auc,drift_score,latency_ms,fairness_gap,"
        "monitoring,privacy_approved,rollback"
    )

    try:
        line = sys.stdin.readline()

        if not line.strip():
            raise ValueError("Input cannot be empty.")

        data = parse_input(line)
        result = assess(data)

        print("\nASSESSMENT RESULTS")
        print("-" * 55)

        for name, passed, _ in result.checks:
            print(f"[{'PASS' if passed else 'FAIL'}] {name}")

        print(f"\nReadiness score: {result.score}/11")
        print(f"Decision: {result.decision}")

        if result.recommendations:
            print("\nRECOMMENDED ACTIONS")

            for index, recommendation in enumerate(
                result.recommendations, 1
            ):
                print(f"{index}. {recommendation}")
        else:
            print("\nAll assessment checks passed.")

        return 0

    except (ValueError, OverflowError) as error:
        print(f"Input error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
