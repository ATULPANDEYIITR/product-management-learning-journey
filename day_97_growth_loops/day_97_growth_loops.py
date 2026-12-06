#!/usr/bin/env python3
"""
Growth Loop Simulation Engine

Models five growth-loop categories:
1. Viral loops
2. Content loops
3. Paid acquisition loops
4. Referral loops
5. Product-led growth loops

Uses cohort simulation, conversion tracking, attribution,
unit economics, loop efficiency, and growth forecasting.
"""

from __future__ import annotations

import json
import math
import statistics
import unittest
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from typing import Any


class LoopType(str, Enum):
    VIRAL = "viral"
    CONTENT = "content"
    PAID = "paid"
    REFERRAL = "referral"
    PRODUCT_LED = "product_led"


class LoopStatus(str, Enum):
    ACTIVE = "active"
    PAUSED = "paused"
    FAILED = "failed"


class GrowthError(Exception):
    """Base exception for growth-loop operations."""


class ValidationError(GrowthError):
    pass


class InsufficientDataError(GrowthError):
    pass


@dataclass(frozen=True)
class LoopMetrics:
    visitors: int
    conversion_rate: float
    output_per_conversion: float
    retention_rate: float = 1.0
    cost_per_visitor: float = 0.0
    revenue_per_conversion: float = 0.0

    def __post_init__(self) -> None:
        if self.visitors < 0:
            raise ValidationError("Visitors cannot be negative.")

        for name, value in (
            ("conversion_rate", self.conversion_rate),
            ("retention_rate", self.retention_rate),
        ):
            if not 0 <= value <= 1:
                raise ValidationError(f"{name} must be between 0 and 1.")

        if self.output_per_conversion < 0:
            raise ValidationError("Output cannot be negative.")

        if self.cost_per_visitor < 0 or self.revenue_per_conversion < 0:
            raise ValidationError("Financial metrics cannot be negative.")

    @property
    def conversions(self) -> float:
        return self.visitors * self.conversion_rate

    @property
    def generated_users(self) -> float:
        return self.conversions * self.output_per_conversion

    @property
    def retained_users(self) -> float:
        return self.generated_users * self.retention_rate

    @property
    def cost(self) -> float:
        return self.visitors * self.cost_per_visitor

    @property
    def revenue(self) -> float:
        return self.conversions * self.revenue_per_conversion

    @property
    def contribution_margin(self) -> float:
        return self.revenue - self.cost

    @property
    def viral_coefficient(self) -> float:
        return self.conversion_rate * self.output_per_conversion

    @property
    def payback_ratio(self) -> float:
        if self.cost == 0:
            return math.inf if self.revenue > 0 else 0.0
        return self.revenue / self.cost


@dataclass
class GrowthLoop:
    name: str
    loop_type: LoopType
    metrics: LoopMetrics
    status: LoopStatus = LoopStatus.ACTIVE
    experiments: list[dict[str, Any]] = field(default_factory=list)

    def __post_init__(self) -> None:
        self.name = self.name.strip()
        if not self.name or len(self.name) > 100:
            raise ValidationError("Loop name must contain 1-100 characters.")

    def evaluate(self) -> dict[str, Any]:
        coefficient = self.metrics.viral_coefficient

        return {
            "name": self.name,
            "type": self.loop_type.value,
            "status": self.status.value,
            "visitors": self.metrics.visitors,
            "conversions": round(self.metrics.conversions, 2),
            "generated_users": round(self.metrics.generated_users, 2),
            "retained_users": round(self.metrics.retained_users, 2),
            "growth_coefficient": round(coefficient, 4),
            "cost": round(self.metrics.cost, 2),
            "revenue": round(self.metrics.revenue, 2),
            "contribution_margin": round(
                self.metrics.contribution_margin, 2
            ),
            "payback_ratio": (
                round(self.metrics.payback_ratio, 4)
                if math.isfinite(self.metrics.payback_ratio)
                else "infinite"
            ),
            "self_sustaining": coefficient > 1,
        }

    def record_experiment(
        self,
        hypothesis: str,
        baseline: float,
        observed: float,
    ) -> None:
        if not hypothesis.strip():
            raise ValidationError("Experiment hypothesis is required.")

        if not all(math.isfinite(x) for x in (baseline, observed)):
            raise ValidationError("Experiment measurements must be finite.")

        self.experiments.append({
            "hypothesis": hypothesis,
            "baseline": baseline,
            "observed": observed,
            "absolute_change": observed - baseline,
            "relative_change": (
                (observed - baseline) / baseline
                if baseline != 0 else None
            ),
            "timestamp": datetime.now(timezone.utc).isoformat(),
        })


class GrowthEngine:
    """Coordinates independent growth loops and period simulations."""

    def __init__(self) -> None:
        self.loops: dict[str, GrowthLoop] = {}
        self.history: list[dict[str, Any]] = []

    def register(self, loop: GrowthLoop) -> None:
        key = loop.name.casefold()

        if key in self.loops:
            raise ValidationError("A loop with this name already exists.")

        self.loops[key] = loop

    def get(self, name: str) -> GrowthLoop:
        try:
            return self.loops[name.casefold()]
        except KeyError as exc:
            raise ValidationError(f"Unknown growth loop: {name}") from exc

    def simulate(
        self,
        periods: int,
        initial_users: int,
        market_limit: int = 1_000_000,
    ) -> list[dict[str, Any]]:
        if periods <= 0 or initial_users < 0 or market_limit <= 0:
            raise ValidationError("Invalid simulation parameters.")

        active = [
            loop for loop in self.loops.values()
            if loop.status == LoopStatus.ACTIVE
        ]

        if not active:
            raise InsufficientDataError("No active growth loops.")

        users = float(initial_users)
        results = []

        for period in range(1, periods + 1):
            if users >= market_limit:
                users = float(market_limit)

            total_generated = 0.0

            for loop in active:
                # Each loop receives an equal share of the available cohort.
                allocated_users = users / len(active)

                total_generated += (
                    allocated_users
                    * loop.metrics.conversion_rate
                    * loop.metrics.output_per_conversion
                    * loop.metrics.retention_rate
                )

            next_users = min(
                market_limit,
                users + total_generated
            )

            result = {
                "period": period,
                "starting_users": round(users, 2),
                "generated_users": round(total_generated, 2),
                "ending_users": round(next_users, 2),
                "growth_rate": (
                    round((next_users - users) / users, 4)
                    if users > 0 else None
                ),
            }

            results.append(result)
            users = next_users

        self.history.extend(results)
        return results

    def portfolio_report(self) -> dict[str, Any]:
        evaluations = [
            loop.evaluate() for loop in self.loops.values()
        ]

        if not evaluations:
            raise InsufficientDataError("No growth loops registered.")

        total_cost = sum(item["cost"] for item in evaluations)
        total_revenue = sum(item["revenue"] for item in evaluations)

        coefficients = [
            item["growth_coefficient"] for item in evaluations
        ]

        return {
            "loop_count": len(evaluations),
            "loops": evaluations,
            "total_cost": round(total_cost, 2),
            "total_revenue": round(total_revenue, 2),
            "portfolio_margin": round(
                total_revenue - total_cost, 2
            ),
            "average_coefficient": round(
                statistics.mean(coefficients), 4
            ),
            "self_sustaining_loops": sum(
                item["self_sustaining"] for item in evaluations
            ),
        }

    def export(self, filename: str) -> None:
        destination = Path(filename).resolve()

        if destination.suffix.lower() != ".json":
            raise ValidationError("Export must use a JSON file.")

        payload = {
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "report": self.portfolio_report(),
            "history": self.history,
            "experiments": {
                loop.name: loop.experiments
                for loop in self.loops.values()
            },
        }

        # Prevent partially written reports.
        temporary = destination.with_suffix(".json.tmp")

        try:
            temporary.write_text(
                json.dumps(payload, indent=2),
                encoding="utf-8",
            )
            temporary.replace(destination)
        except OSError:
            temporary.unlink(missing_ok=True)
            raise


def create_sample_engine() -> GrowthEngine:
    engine = GrowthEngine()

    samples = [
        GrowthLoop(
            "Social Sharing",
            LoopType.VIRAL,
            LoopMetrics(10000, 0.12, 1.8, 0.70, 0, 0),
        ),
        GrowthLoop(
            "Search Content",
            LoopType.CONTENT,
            LoopMetrics(8000, 0.08, 1.4, 0.75, 0.10, 25),
        ),
        GrowthLoop(
            "Paid Acquisition",
            LoopType.PAID,
            LoopMetrics(5000, 0.10, 1.0, 0.80, 2.50, 40),
        ),
        GrowthLoop(
            "Customer Referral",
            LoopType.REFERRAL,
            LoopMetrics(3000, 0.25, 1.5, 0.85, 0.50, 30),
        ),
        GrowthLoop(
            "Product Invitations",
            LoopType.PRODUCT_LED,
            LoopMetrics(6000, 0.15, 2.0, 0.80, 0.20, 35),
        ),
    ]

    for sample in samples:
        engine.register(sample)

    return engine


class GrowthEngineTests(unittest.TestCase):

    def test_viral_coefficient(self) -> None:
        metrics = LoopMetrics(100, 0.2, 2)
        self.assertAlmostEqual(metrics.viral_coefficient, 0.4)

    def test_invalid_conversion(self) -> None:
        with self.assertRaises(ValidationError):
            LoopMetrics(100, 1.5, 2)

    def test_duplicate_registration(self) -> None:
        engine = create_sample_engine()
        with self.assertRaises(ValidationError):
            engine.register(engine.get("Social Sharing"))

    def test_simulation(self) -> None:
        engine = create_sample_engine()
        results = engine.simulate(3, 1000)
        self.assertEqual(len(results), 3)
        self.assertGreater(results[-1]["ending_users"], 1000)

    def test_experiment(self) -> None:
        engine = create_sample_engine()
        loop = engine.get("Customer Referral")
        loop.record_experiment("Improve invitation flow", 0.20, 0.25)
        self.assertEqual(len(loop.experiments), 1)


def main() -> None:
    engine = create_sample_engine()

    engine.get("Customer Referral").record_experiment(
        "Improve invitation conversion",
        0.20,
        0.25,
    )

    print("GROWTH LOOP PORTFOLIO")
    print(json.dumps(engine.portfolio_report(), indent=2))

    print("\nGROWTH FORECAST")
    print(json.dumps(engine.simulate(6, 10000), indent=2))

    print("\nVALIDATION TESTS")
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(
        GrowthEngineTests
    )
    result = unittest.TextTestRunner(verbosity=2).run(suite)

    if not result.wasSuccessful():
        raise SystemExit(1)


if __name__ == "__main__":
    main()
