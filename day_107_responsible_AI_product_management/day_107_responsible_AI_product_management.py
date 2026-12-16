#!/usr/bin/env python3
"""
Responsible AI Product Management
Evaluates an AI product across six responsible AI dimensions:
bias, fairness, explainability, privacy, safety, and governance.
"""

from dataclasses import dataclass
from typing import Dict


@dataclass
class Dimension:
    score: float
    evidence_available: bool


class ResponsibleAIAssessor:
    THRESHOLD = 70.0
    BLOCK_THRESHOLD = 50.0
    APPROVAL_THRESHOLD = 80.0

    DIMENSIONS = [
        "Bias",
        "Fairness",
        "Explainability",
        "Privacy",
        "Safety",
        "Governance"
    ]

    def __init__(self, assessments: Dict[str, Dimension]):
        self.assessments = assessments
        self.validate()

    def validate(self):
        if set(self.assessments) != set(self.DIMENSIONS):
            raise ValueError("Exactly six required dimensions must be provided.")

        for name, assessment in self.assessments.items():
            if not isinstance(assessment.score, (int, float)):
                raise ValueError(f"Invalid score for {name}.")

            if not 0 <= assessment.score <= 100:
                raise ValueError(f"{name} score must be between 0 and 100.")

            if not isinstance(assessment.evidence_available, bool):
                raise ValueError(f"Invalid evidence status for {name}.")

    def evaluate(self):
        scores = [
            self.assessments[name].score
            for name in self.DIMENSIONS
        ]

        average = sum(scores) / len(scores)

        missing_evidence = [
            name for name in self.DIMENSIONS
            if not self.assessments[name].evidence_available
        ]

        weak_dimensions = [
            name for name in self.DIMENSIONS
            if self.assessments[name].score < self.THRESHOLD
        ]

        critical_dimensions = [
            name for name in self.DIMENSIONS
            if self.assessments[name].score < self.BLOCK_THRESHOLD
        ]

        if missing_evidence or critical_dimensions:
            decision = "BLOCK"
        elif average >= self.APPROVAL_THRESHOLD and not weak_dimensions:
            decision = "APPROVE"
        else:
            decision = "CONDITIONAL APPROVAL"

        return {
            "average_score": round(average, 2),
            "decision": decision,
            "missing_evidence": missing_evidence,
            "weak_dimensions": weak_dimensions,
            "critical_dimensions": critical_dimensions
        }

    def display_report(self):
        result = self.evaluate()

        print("\n" + "=" * 60)
        print("RESPONSIBLE AI PRODUCT ASSESSMENT")
        print("=" * 60)

        for name in self.DIMENSIONS:
            assessment = self.assessments[name]
            evidence = (
                "AVAILABLE"
                if assessment.evidence_available
                else "MISSING"
            )

            print(
                f"{name:<20} "
                f"Score: {assessment.score:>6.2f} "
                f"Evidence: {evidence}"
            )

        print("-" * 60)
        print(f"Overall Score: {result['average_score']}/100")
        print(f"Release Decision: {result['decision']}")

        for category in (
            "missing_evidence",
            "weak_dimensions",
            "critical_dimensions"
        ):
            print(f"{category.replace('_', ' ').title()}: "
                  f"{result[category] or 'None'}")

        print("=" * 60)


def main():
    assessments = {}

    print("Responsible AI Product Management Assessment")
    print("Enter a score from 0 to 100 and evidence availability.")

    try:
        for dimension in ResponsibleAIAssessor.DIMENSIONS:
            score = float(input(f"\n{dimension} score: ").strip())

            evidence_input = input(
                f"{dimension} evidence available? (yes/no): "
            ).strip().lower()

            if evidence_input not in ("yes", "no"):
                raise ValueError("Evidence must be yes or no.")

            assessments[dimension] = Dimension(
                score=score,
                evidence_available=(evidence_input == "yes")
            )

        assessor = ResponsibleAIAssessor(assessments)
        assessor.display_report()

    except (ValueError, EOFError) as error:
        print(f"Assessment error: {error}")
        raise SystemExit(1)


if __name__ == "__main__":
    main()
