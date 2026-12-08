#!/usr/bin/env python3
"""
Product-Market Fit (PMF) Measurement and Validation System

Measures:
- Sean Ellis PMF survey
- Customer retention
- Cohort retention
- Organic growth
- Customer acquisition and referral behavior
- Qualitative customer signals
- Product-market fit readiness

Python 3.10+
Standard library only.
"""

from __future__ import annotations

import csv
import json
import logging
import statistics
from collections import defaultdict
from dataclasses import asdict, dataclass, field
from datetime import date, datetime, timedelta
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("pmf")


class PMFError(Exception):
    """Base exception for PMF processing."""


class ValidationError(PMFError):
    """Invalid product or customer data."""


class SignalType(Enum):
    RETENTION = "retention"
    REFERRAL = "referral"
    WILLINGNESS_TO_PAY = "willingness_to_pay"
    WORKFLOW_DEPENDENCY = "workflow_dependency"
    CUSTOMER_URGENCY = "customer_urgency"
    COMPETITOR_REPLACEMENT = "competitor_replacement"
    FEATURE_USAGE = "feature_usage"


@dataclass(frozen=True)
class Customer:
    customer_id: str
    signup_date: date
    acquisition_channel: str
    is_active: bool
    monthly_revenue: float
    referred_customers: int = 0

    def __post_init__(self):
        if not self.customer_id.strip():
            raise ValidationError("Customer ID cannot be empty.")
        if self.monthly_revenue < 0:
            raise ValidationError("Revenue cannot be negative.")
        if self.referred_customers < 0:
            raise ValidationError("Referral count cannot be negative.")
        if not self.acquisition_channel.strip():
            raise ValidationError("Acquisition channel is required.")


@dataclass(frozen=True)
class UsageEvent:
    customer_id: str
    event_date: date
    event_name: str

    def __post_init__(self):
        if not self.customer_id or not self.event_name.strip():
            raise ValidationError("Usage event requires customer and event name.")


@dataclass(frozen=True)
class EllisResponse:
    respondent_id: str
    answer: str
    would_miss_product: bool = False

    def __post_init__(self):
        allowed = {
            "very disappointed",
            "somewhat disappointed",
            "not disappointed",
            "not applicable"
        }
        if self.answer.lower() not in allowed:
            raise ValidationError(f"Invalid Sean Ellis response: {self.answer}")


@dataclass(frozen=True)
class QualitativeSignal:
    signal_id: str
    customer_id: str
    signal_type: SignalType
    strength: int
    evidence: str
    observed_date: date

    def __post_init__(self):
        if not 1 <= self.strength <= 5:
            raise ValidationError("Signal strength must be between 1 and 5.")
        if not self.evidence.strip():
            raise ValidationError("Evidence cannot be empty.")


@dataclass
class PMFReport:
    survey_score: float
    survey_sample_size: int
    retention_rate: float
    organic_acquisition_share: float
    referral_rate: float
    qualitative_score: float
    active_customers: int
    revenue: float
    pmf_indicators: dict[str, bool]
    warnings: list[str] = field(default_factory=list)


class ProductMarketFitAnalyzer:

    def __init__(
        self,
        customers: list[Customer],
        survey_responses: list[EllisResponse],
        events: list[UsageEvent],
        signals: list[QualitativeSignal]
    ):
        self.customers = {c.customer_id: c for c in customers}
        self.responses = survey_responses
        self.events = events
        self.signals = signals

        if len(self.customers) != len(customers):
            raise ValidationError("Duplicate customer IDs detected.")

        for event in events:
            if event.customer_id not in self.customers:
                raise ValidationError(
                    f"Unknown customer in event: {event.customer_id}"
                )

        for signal in signals:
            if signal.customer_id not in self.customers:
                raise ValidationError(
                    f"Unknown customer in signal: {signal.customer_id}"
                )

        respondent_ids = [r.respondent_id for r in survey_responses]
        if len(respondent_ids) != len(set(respondent_ids)):
            raise ValidationError("Duplicate survey respondents detected.")

    def sean_ellis_score(self) -> tuple[float, int]:
        """
        Percentage answering 'very disappointed'.

        The commonly used 40% benchmark is a diagnostic heuristic,
        not proof of product-market fit.
        """
        if not self.responses:
            return 0.0, 0

        very_disappointed = sum(
            r.answer.lower() == "very disappointed"
            for r in self.responses
        )

        score = very_disappointed / len(self.responses) * 100
        return round(score, 2), len(self.responses)

    def customer_retention(
        self,
        start_date: date,
        end_date: date
    ) -> float:
        if end_date <= start_date:
            raise ValidationError("End date must follow start date.")

        eligible = [
            c for c in self.customers.values()
            if start_date <= c.signup_date <= end_date
        ]

        if not eligible:
            return 0.0

        active_ids = {
            e.customer_id for e in self.events
            if e.event_date >= end_date
        }

        retained = sum(
            c.customer_id in active_ids for c in eligible
        )

        return round(retained / len(eligible) * 100, 2)

    def cohort_retention(self) -> dict[str, dict[int, float]]:
        """
        Signup-month cohorts.
        Month 0 represents signup month.
        Later months measure returning customers.
        """
        cohorts: dict[str, set[str]] = defaultdict(set)
        activity: dict[str, set[str]] = defaultdict(set)

        for customer in self.customers.values():
            cohort = customer.signup_date.strftime("%Y-%m")
            cohorts[cohort].add(customer.customer_id)

        for event in self.events:
            activity[event.customer_id].add(
                event.event_date.strftime("%Y-%m")
            )

        results = {}

        for cohort, customer_ids in cohorts.items():
            cohort_date = datetime.strptime(cohort, "%Y-%m")
            results[cohort] = {}

            for customer_month in range(12):
                target_month = (
                    cohort_date.replace(day=1)
                    + timedelta(days=32 * customer_month)
                ).replace(day=1).strftime("%Y-%m")

                if customer_month == 0:
                    retained = len(customer_ids)
                else:
                    retained = sum(
                        target_month in activity[cid]
                        for cid in customer_ids
                    )

                results[cohort][customer_month] = round(
                    retained / len(customer_ids) * 100, 2
                )

        return results

    def organic_growth(self) -> tuple[float, float]:
        total = len(self.customers)

        if total == 0:
            return 0.0, 0.0

        organic_channels = {
            "organic", "referral", "word_of_mouth"
        }

        organic = sum(
            c.acquisition_channel.lower() in organic_channels
            for c in self.customers.values()
        )

        referrals = sum(
            c.referred_customers for c in self.customers.values()
        )

        return (
            round(organic / total * 100, 2),
            round(referrals / total, 2)
        )

    def qualitative_analysis(self) -> float:
        if not self.signals:
            return 0.0

        return round(
            statistics.mean(s.strength for s in self.signals) / 5 * 100,
            2
        )

    def usage_frequency(self) -> dict[str, int]:
        frequency = defaultdict(int)

        for event in self.events:
            frequency[event.customer_id] += 1

        return dict(frequency)

    def generate_report(
        self,
        retention_start: date,
        retention_end: date
    ) -> PMFReport:

        survey_score, sample_size = self.sean_ellis_score()
        retention = self.customer_retention(
            retention_start, retention_end
        )
        organic, referral_rate = self.organic_growth()
        qualitative = self.qualitative_analysis()

        active = sum(c.is_active for c in self.customers.values())
        revenue = sum(
            c.monthly_revenue for c in self.customers.values()
        )

        indicators = {
            "sean_ellis_benchmark": survey_score >= 40,
            "retention_benchmark": retention >= 40,
            "organic_growth_present": organic >= 20,
            "qualitative_signals_present": qualitative >= 60,
            "active_customer_base": active > 0
        }

        warnings = []

        if sample_size < 40:
            warnings.append(
                "Survey sample is small; interpret the score cautiously."
            )

        if not self.events:
            warnings.append("No usage events available.")

        if not self.signals:
            warnings.append("No qualitative customer evidence available.")

        if not self.customers:
            warnings.append("No customer records available.")

        return PMFReport(
            survey_score=survey_score,
            survey_sample_size=sample_size,
            retention_rate=retention,
            organic_acquisition_share=organic,
            referral_rate=referral_rate,
            qualitative_score=qualitative,
            active_customers=active,
            revenue=round(revenue, 2),
            pmf_indicators=indicators,
            warnings=warnings
        )

    @staticmethod
    def classify(report: PMFReport) -> str:
        """
        Multi-signal classification.
        It deliberately avoids declaring PMF from one metric.
        """
        passed = sum(report.pmf_indicators.values())

        if (
            report.survey_sample_size >= 40
            and report.pmf_indicators["sean_ellis_benchmark"]
            and report.pmf_indicators["retention_benchmark"]
            and passed >= 4
        ):
            return "STRONG_PMF_EVIDENCE"

        if passed >= 3:
            return "EMERGING_PMF_EVIDENCE"

        return "PMF_NOT_YET_VALIDATED"


def save_report(report: PMFReport, filename: str) -> None:
    path = Path(filename)

    if path.suffix.lower() != ".json":
        raise ValidationError("Report must use a JSON file extension.")

    payload = asdict(report)

    with path.open("w", encoding="utf-8") as file:
        json.dump(payload, file, indent=2)


def export_cohorts(
    cohorts: dict[str, dict[int, float]],
    filename: str
) -> None:
    with open(filename, "w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file)
        writer.writerow(["cohort", "month", "retention_percentage"])

        for cohort, months in sorted(cohorts.items()):
            for month, retention in sorted(months.items()):
                writer.writerow([cohort, month, retention])


def build_example() -> ProductMarketFitAnalyzer:
    customers = [
        Customer("C001", date(2026, 1, 5), "organic", True, 999, 3),
        Customer("C002", date(2026, 1, 10), "paid", True, 499, 1),
        Customer("C003", date(2026, 2, 3), "referral", True, 999, 4),
        Customer("C004", date(2026, 2, 15), "paid", False, 0, 0),
        Customer("C005", date(2026, 3, 1), "word_of_mouth", True, 1499, 2),
        Customer("C006", date(2026, 3, 8), "organic", True, 999, 1),
    ]

    responses = [
        EllisResponse("R001", "very disappointed"),
        EllisResponse("R002", "very disappointed"),
        EllisResponse("R003", "very disappointed"),
        EllisResponse("R004", "somewhat disappointed"),
        EllisResponse("R005", "not disappointed"),
        EllisResponse("R006", "very disappointed"),
    ]

    events = [
        UsageEvent("C001", date(2026, 3, 1), "core_action"),
        UsageEvent("C001", date(2026, 4, 1), "core_action"),
        UsageEvent("C002", date(2026, 3, 2), "core_action"),
        UsageEvent("C003", date(2026, 4, 2), "core_action"),
        UsageEvent("C005", date(2026, 4, 3), "core_action"),
        UsageEvent("C006", date(2026, 4, 4), "core_action"),
    ]

    signals = [
        QualitativeSignal(
            "S001", "C001", SignalType.WORKFLOW_DEPENDENCY,
            5, "Uses the product daily for a critical workflow.",
            date(2026, 4, 1)
        ),
        QualitativeSignal(
            "S002", "C003", SignalType.REFERRAL,
            4, "Introduced three colleagues.",
            date(2026, 4, 2)
        ),
        QualitativeSignal(
            "S003", "C005", SignalType.WILLINGNESS_TO_PAY,
            5, "Renewed at the higher subscription price.",
            date(2026, 4, 3)
        ),
        QualitativeSignal(
            "S004", "C006", SignalType.CUSTOMER_URGENCY,
            4, "Requested faster onboarding.",
            date(2026, 4, 4)
        ),
    ]

    return ProductMarketFitAnalyzer(
        customers, responses, events, signals
    )


def main() -> None:
    analyzer = build_example()

    report = analyzer.generate_report(
        date(2026, 1, 1),
        date(2026, 3, 31)
    )

    print("\nPRODUCT-MARKET FIT REPORT")
    print("=" * 45)
    print(json.dumps(asdict(report), indent=2))
    print("\nClassification:", analyzer.classify(report))

    print("\nCOHORT RETENTION")
    cohorts = analyzer.cohort_retention()
    for cohort, values in sorted(cohorts.items()):
        print(cohort, values)

    save_report(report, "pmf_report.json")
    export_cohorts(cohorts, "pmf_cohorts.csv")

    # Basic correctness checks.
    assert 0 <= report.survey_score <= 100
    assert 0 <= report.retention_rate <= 100
    assert 0 <= report.qualitative_score <= 100

    print("\nReports exported successfully.")


if __name__ == "__main__":
    try:
        main()
    except (PMFError, OSError, ValueError) as exc:
        logger.exception("PMF analysis failed: %s", exc)
        raise SystemExit(1)
