#!/usr/bin/env python3
"""
Product Positioning Engine

Models competitive positioning, customer segments, differentiation,
value propositions, competitor comparisons, and positioning effectiveness.

Python 3.10+
Standard-library only.
"""

from __future__ import annotations

import json
import logging
import statistics
from dataclasses import asdict, dataclass, field
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("product_positioning")


class PositioningError(Exception):
    """Base exception for positioning operations."""


class ValidationError(PositioningError):
    """Raised when product or market data is invalid."""


class DuplicateProductError(PositioningError):
    """Raised when a product identifier already exists."""


class InsufficientEvidenceError(PositioningError):
    """Raised when positioning evidence is insufficient."""


class Strategy(Enum):
    COST_LEADERSHIP = "cost_leadership"
    DIFFERENTIATION = "differentiation"
    FOCUS = "focus"
    PREMIUM = "premium"
    BALANCED = "balanced"


class MarketPosition(Enum):
    LEADER = "leader"
    CHALLENGER = "challenger"
    FOLLOWER = "follower"
    NICHE = "niche"


@dataclass(frozen=True)
class CustomerSegment:
    name: str
    needs: tuple[str, ...]
    price_sensitivity: float
    quality_importance: float
    innovation_importance: float

    def __post_init__(self):
        if not self.name.strip():
            raise ValidationError("Customer segment name cannot be empty.")

        for value in (
            self.price_sensitivity,
            self.quality_importance,
            self.innovation_importance
        ):
            if not 0 <= value <= 10:
                raise ValidationError("Segment preferences must be between 0 and 10.")

        if not self.needs:
            raise ValidationError("A segment must have at least one customer need.")


@dataclass
class Product:
    product_id: str
    name: str
    company: str
    category: str
    price: float
    quality: float
    innovation: float
    reliability: float
    customer_support: float
    features: set[str] = field(default_factory=set)
    claims: list[str] = field(default_factory=list)

    def __post_init__(self):
        self.product_id = self.product_id.strip()
        self.name = self.name.strip()
        self.company = self.company.strip()
        self.category = self.category.strip()

        if not all((self.product_id, self.name, self.company, self.category)):
            raise ValidationError("Product identity fields are required.")

        if self.price <= 0:
            raise ValidationError("Product price must be positive.")

        for attribute in (
            self.quality,
            self.innovation,
            self.reliability,
            self.customer_support
        ):
            if not 0 <= attribute <= 10:
                raise ValidationError("Product ratings must be between 0 and 10.")

        self.features = {feature.strip().lower() for feature in self.features}
        if "" in self.features:
            raise ValidationError("Feature names cannot be empty.")


@dataclass(frozen=True)
class PositioningPolicy:
    weights: dict[str, float]
    minimum_differentiation: float = 1.0
    minimum_evidence_count: int = 1

    def __post_init__(self):
        expected = {
            "price",
            "quality",
            "innovation",
            "reliability",
            "customer_support"
        }

        if set(self.weights) != expected:
            raise ValidationError("Policy must define all five evaluation weights.")

        if any(value < 0 for value in self.weights.values()):
            raise ValidationError("Weights cannot be negative.")

        if sum(self.weights.values()) <= 0:
            raise ValidationError("At least one weight must be positive.")

        if self.minimum_differentiation < 0:
            raise ValidationError("Differentiation threshold cannot be negative.")

        if self.minimum_evidence_count < 1:
            raise ValidationError("Minimum evidence count must be positive.")


@dataclass
class PositioningResult:
    product_id: str
    segment_name: str
    weighted_score: float
    market_position: str
    strategy: str
    differentiation: dict[str, float]
    competitive_advantages: list[str]
    competitive_gaps: list[str]
    value_proposition: str


class PositioningEngine:
    """Evaluates products against competitors and customer requirements."""

    def __init__(self, policy: PositioningPolicy):
        self.policy = policy
        self.products: dict[str, Product] = {}
        self.segments: dict[str, CustomerSegment] = {}

    def add_product(self, product: Product) -> None:
        if product.product_id in self.products:
            raise DuplicateProductError(product.product_id)

        self.products[product.product_id] = product
        logger.info("Registered product: %s", product.name)

    def add_segment(self, segment: CustomerSegment) -> None:
        key = segment.name.lower()

        if key in self.segments:
            raise ValidationError(f"Segment already exists: {segment.name}")

        self.segments[key] = segment

    @staticmethod
    def _normalize_price(price: float, maximum_price: float) -> float:
        """Converts price into a comparable 0-10 affordability score."""
        if maximum_price <= 0:
            raise ValidationError("Maximum price must be positive.")

        return max(0.0, min(10.0, 10 * (1 - price / maximum_price)))

    def _product_attributes(
        self,
        product: Product,
        maximum_price: float
    ) -> dict[str, float]:
        return {
            "price": self._normalize_price(product.price, maximum_price),
            "quality": product.quality,
            "innovation": product.innovation,
            "reliability": product.reliability,
            "customer_support": product.customer_support
        }

    def _segment_weights(
        self,
        segment: CustomerSegment
    ) -> dict[str, float]:
        raw = {
            "price": segment.price_sensitivity,
            "quality": segment.quality_importance,
            "innovation": segment.innovation_importance,
            "reliability": segment.quality_importance,
            "customer_support": segment.quality_importance
        }

        combined = {
            key: value * self.policy.weights[key]
            for key, value in raw.items()
        }

        total = sum(combined.values())

        if total == 0:
            raise ValidationError("Customer segment has no measurable preferences.")

        return {key: value / total for key, value in combined.items()}

    def score(
        self,
        product: Product,
        segment: CustomerSegment,
        maximum_price: float
    ) -> float:
        attributes = self._product_attributes(product, maximum_price)
        weights = self._segment_weights(segment)

        return round(
            sum(attributes[key] * weights[key] for key in weights),
            2
        )

    def compare(
        self,
        product_id: str,
        segment_name: str,
        competitor_ids: list[str]
    ) -> PositioningResult:
        if product_id not in self.products:
            raise ValidationError("Unknown target product.")

        if segment_name.lower() not in self.segments:
            raise ValidationError("Unknown customer segment.")

        if not competitor_ids:
            raise InsufficientEvidenceError("At least one competitor is required.")

        if len(competitor_ids) != len(set(competitor_ids)):
            raise ValidationError("Duplicate competitor identifiers.")

        target = self.products[product_id]
        competitors = []

        for competitor_id in competitor_ids:
            if competitor_id not in self.products:
                raise ValidationError(f"Unknown competitor: {competitor_id}")

            competitor = self.products[competitor_id]

            if competitor.category != target.category:
                raise ValidationError(
                    "Competitive comparison requires matching categories."
                )

            competitors.append(competitor)

        if any(c.product_id == target.product_id for c in competitors):
            raise ValidationError("A product cannot compete against itself.")

        segment = self.segments[segment_name.lower()]
        maximum_price = max(
            [target.price] + [competitor.price for competitor in competitors]
        )

        target_score = self.score(target, segment, maximum_price)

        competitor_scores = [
            self.score(competitor, segment, maximum_price)
            for competitor in competitors
        ]

        market_scores = [target_score] + competitor_scores
        market_average = statistics.mean(market_scores)

        if target_score == max(market_scores):
            position = MarketPosition.LEADER
        elif target_score > market_average:
            position = MarketPosition.CHALLENGER
        else:
            position = MarketPosition.FOLLOWER

        if len(competitors) == 1:
            differentiation = target_score - competitor_scores[0]
        else:
            differentiation = target_score - statistics.mean(competitor_scores)

        target_attributes = self._product_attributes(target, maximum_price)

        competitor_attributes = [
            self._product_attributes(c, maximum_price)
            for c in competitors
        ]

        differences = {
            attribute: round(
                target_attributes[attribute] -
                statistics.mean(
                    item[attribute] for item in competitor_attributes
                ),
                2
            )
            for attribute in target_attributes
        }

        advantages = [
            attribute for attribute, difference in differences.items()
            if difference >= self.policy.minimum_differentiation
        ]

        gaps = [
            attribute for attribute, difference in differences.items()
            if difference <= -self.policy.minimum_differentiation
        ]

        if differences["price"] >= 2:
            strategy = Strategy.COST_LEADERSHIP
        elif differences["innovation"] >= 2 or differences["quality"] >= 2:
            strategy = Strategy.DIFFERENTIATION
        elif target_score >= 8:
            strategy = Strategy.PREMIUM
        elif advantages:
            strategy = Strategy.FOCUS
        else:
            strategy = Strategy.BALANCED

        strongest = max(differences, key=differences.get)

        if differences[strongest] > 0:
            proposition = (
                f"For {segment.name}, {target.name} provides "
                f"{strongest.replace('_', ' ')} as a measurable advantage "
                f"compared with evaluated alternatives."
            )
        else:
            proposition = (
                f"{target.name} serves {segment.name} through its "
                f"combined product attributes. Further differentiation "
                f"requires additional customer and market evidence."
            )

        return PositioningResult(
            product_id=target.product_id,
            segment_name=segment.name,
            weighted_score=target_score,
            market_position=position.value,
            strategy=strategy.value,
            differentiation=differences,
            competitive_advantages=advantages,
            competitive_gaps=gaps,
            value_proposition=proposition
        )

    def evaluate_all(self, segment_name: str) -> list[dict]:
        if len(self.products) < 2:
            raise InsufficientEvidenceError(
                "At least two products are required."
            )

        results = []

        for product_id in self.products:
            competitors = [
                other_id
                for other_id, other in self.products.items()
                if other_id != product_id
                and other.category == self.products[product_id].category
            ]

            if not competitors:
                continue

            result = self.compare(
                product_id,
                segment_name,
                competitors
            )

            results.append(asdict(result))

        return sorted(
            results,
            key=lambda item: item["weighted_score"],
            reverse=True
        )

    def save_report(self, results: list[dict], filename: str) -> None:
        """Writes reports safely without exposing executable serialized objects."""
        destination = Path(filename)

        if destination.suffix.lower() != ".json":
            raise ValidationError("Report filename must end in .json.")

        if destination.exists() and destination.is_dir():
            raise ValidationError("Report destination is a directory.")

        destination.parent.mkdir(parents=True, exist_ok=True)

        temporary = destination.with_name(destination.name + ".tmp")

        try:
            temporary.write_text(
                json.dumps(results, indent=2, ensure_ascii=False),
                encoding="utf-8"
            )
            temporary.replace(destination)
        except OSError:
            temporary.unlink(missing_ok=True)
            raise


def build_demo() -> PositioningEngine:
    policy = PositioningPolicy(
        weights={
            "price": 1.0,
            "quality": 1.0,
            "innovation": 1.0,
            "reliability": 1.0,
            "customer_support": 0.8
        },
        minimum_differentiation=1.0
    )

    engine = PositioningEngine(policy)

    engine.add_segment(
        CustomerSegment(
            name="Enterprise Technology Buyers",
            needs=(
                "security",
                "reliability",
                "scalability",
                "technical support"
            ),
            price_sensitivity=4,
            quality_importance=9,
            innovation_importance=8
        )
    )

    engine.add_product(
        Product(
            product_id="P001",
            name="Nexus Enterprise",
            company="Nexus Systems",
            category="Enterprise Software",
            price=1200,
            quality=9.2,
            innovation=9.0,
            reliability=9.5,
            customer_support=9.0,
            features={"advanced_security", "automation", "analytics"},
            claims=["Enterprise-grade reliability"]
        )
    )

    engine.add_product(
        Product(
            product_id="P002",
            name="Core Business Suite",
            company="Core Technologies",
            category="Enterprise Software",
            price=950,
            quality=8.0,
            innovation=7.0,
            reliability=8.2,
            customer_support=7.5,
            features={"analytics", "reporting"}
        )
    )

    engine.add_product(
        Product(
            product_id="P003",
            name="Velocity Platform",
            company="Velocity Labs",
            category="Enterprise Software",
            price=1500,
            quality=8.7,
            innovation=9.5,
            reliability=8.5,
            customer_support=8.0,
            features={"automation", "advanced_security", "integration"}
        )
    )

    return engine


def main() -> None:
    engine = build_demo()

    results = engine.evaluate_all("Enterprise Technology Buyers")

    print("\nPRODUCT POSITIONING REPORT")
    print("=" * 65)

    for result in results:
        print(f"\nProduct: {result['product_id']}")
        print(f"Segment: {result['segment_name']}")
        print(f"Weighted score: {result['weighted_score']}/10")
        print(f"Market position: {result['market_position']}")
        print(f"Strategy: {result['strategy']}")
        print(f"Advantages: {result['competitive_advantages']}")
        print(f"Gaps: {result['competitive_gaps']}")
        print(f"Value proposition: {result['value_proposition']}")

    engine.save_report(results, "product_positioning_report.json")

    print("\nReport saved successfully.")

    # Basic validation tests.
    assert len(results) == 3
    assert all(0 <= result["weighted_score"] <= 10 for result in results)

    try:
        engine.add_product(engine.products["P001"])
    except DuplicateProductError:
        print("Duplicate product validation passed.")

    try:
        engine.compare("P001", "Unknown Segment", ["P002"])
    except ValidationError:
        print("Invalid segment validation passed.")


if __name__ == "__main__":
    main()
