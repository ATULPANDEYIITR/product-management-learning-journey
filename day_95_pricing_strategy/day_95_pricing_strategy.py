from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Optional
import json
import logging
import math
import statistics
import unittest


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("pricing_engine")


class PricingError(Exception):
    """Base exception for pricing operations."""


class ValidationError(PricingError):
    """Raised when pricing inputs are invalid."""


class Strategy(Enum):
    COST_PLUS = "cost_plus"
    VALUE_BASED = "value_based"
    COMPETITIVE = "competitive"
    FREEMIUM = "freemium"
    SUBSCRIPTION = "subscription"
    USAGE_BASED = "usage_based"


class BillingPeriod(Enum):
    MONTHLY = "monthly"
    ANNUAL = "annual"


@dataclass(frozen=True)
class Product:
    product_id: str
    name: str
    unit_cost: float
    perceived_value: float
    competitor_prices: tuple[float, ...]
    currency: str = "INR"

    def __post_init__(self):
        if not self.product_id.strip() or not self.name.strip():
            raise ValidationError("Product ID and name are required.")
        if not math.isfinite(self.unit_cost) or self.unit_cost < 0:
            raise ValidationError("Unit cost must be finite and nonnegative.")
        if not math.isfinite(self.perceived_value) or self.perceived_value < 0:
            raise ValidationError("Perceived value must be nonnegative.")
        if any(not math.isfinite(p) or p <= 0 for p in self.competitor_prices):
            raise ValidationError("Competitor prices must be positive.")
        if not self.currency.isalpha() or len(self.currency) != 3:
            raise ValidationError("Currency must be a three-letter code.")


@dataclass
class PricingResult:
    product_id: str
    strategy: Strategy
    price: float
    currency: str
    details: dict = field(default_factory=dict)

    def as_dict(self):
        return {
            "product_id": self.product_id,
            "strategy": self.strategy.value,
            "price": round(self.price, 2),
            "currency": self.currency,
            "details": self.details,
        }


class PricingEngine:
    """Evaluates six distinct pricing strategies."""

    @staticmethod
    def validate_price(price: float) -> float:
        if not math.isfinite(price) or price < 0:
            raise ValidationError("Calculated price must be finite and nonnegative.")
        return round(price, 2)

    def cost_plus(self, product: Product, markup_percent: float) -> PricingResult:
        if not math.isfinite(markup_percent) or markup_percent < 0:
            raise ValidationError("Markup must be nonnegative.")

        price = product.unit_cost * (1 + markup_percent / 100)
        return PricingResult(
            product.product_id,
            Strategy.COST_PLUS,
            self.validate_price(price),
            product.currency,
            {
                "unit_cost": product.unit_cost,
                "markup_percent": markup_percent,
                "gross_margin_percent": (
                    round((price - product.unit_cost) / price * 100, 2)
                    if price else None
                ),
            },
        )

    def value_based(
        self,
        product: Product,
        value_capture_percent: float
    ) -> PricingResult:
        if not 0 <= value_capture_percent <= 100:
            raise ValidationError("Value capture must be between 0 and 100.")

        price = product.perceived_value * value_capture_percent / 100
        return PricingResult(
            product.product_id,
            Strategy.VALUE_BASED,
            self.validate_price(price),
            product.currency,
            {
                "perceived_value": product.perceived_value,
                "value_capture_percent": value_capture_percent,
                "remaining_customer_value": round(
                    product.perceived_value - price, 2
                ),
            },
        )

    def competitive(
        self,
        product: Product,
        positioning_percent: float = 0
    ) -> PricingResult:
        if not product.competitor_prices:
            raise ValidationError("Competitive pricing requires competitor data.")
        if not math.isfinite(positioning_percent):
            raise ValidationError("Positioning adjustment must be finite.")

        benchmark = statistics.median(product.competitor_prices)
        price = benchmark * (1 + positioning_percent / 100)

        return PricingResult(
            product.product_id,
            Strategy.COMPETITIVE,
            self.validate_price(price),
            product.currency,
            {
                "competitor_median": benchmark,
                "positioning_percent": positioning_percent,
                "competitor_min": min(product.competitor_prices),
                "competitor_max": max(product.competitor_prices),
            },
        )

    def freemium(
        self,
        product: Product,
        premium_price: float,
        free_limit: int,
        premium_limit: int
    ) -> PricingResult:
        if premium_price <= 0 or not math.isfinite(premium_price):
            raise ValidationError("Premium price must be positive.")
        if free_limit < 0 or premium_limit <= free_limit:
            raise ValidationError("Premium limit must exceed free limit.")

        return PricingResult(
            product.product_id,
            Strategy.FREEMIUM,
            self.validate_price(premium_price),
            product.currency,
            {
                "free_tier_price": 0,
                "free_usage_limit": free_limit,
                "premium_usage_limit": premium_limit,
                "premium_price": premium_price,
            },
        )

    def subscription(
        self,
        product: Product,
        monthly_price: float,
        period: BillingPeriod,
        annual_discount_percent: float = 0
    ) -> PricingResult:
        if not math.isfinite(monthly_price) or monthly_price <= 0:
            raise ValidationError("Monthly subscription price must be positive.")
        if not 0 <= annual_discount_percent < 100:
            raise ValidationError("Annual discount must be between 0 and 100.")

        price = monthly_price
        if period == BillingPeriod.ANNUAL:
            price = monthly_price * 12 * (
                1 - annual_discount_percent / 100
            )

        return PricingResult(
            product.product_id,
            Strategy.SUBSCRIPTION,
            self.validate_price(price),
            product.currency,
            {
                "billing_period": period.value,
                "monthly_equivalent": round(
                    price / 12 if period == BillingPeriod.ANNUAL else price, 2
                ),
                "annual_discount_percent": (
                    annual_discount_percent
                    if period == BillingPeriod.ANNUAL else 0
                ),
                "billing_cycles_per_year": (
                    1 if period == BillingPeriod.ANNUAL else 12
                ),
            },
        )

    def usage_based(
        self,
        product: Product,
        units: int,
        price_per_unit: float,
        included_units: int = 0,
        minimum_charge: float = 0
    ) -> PricingResult:
        if units < 0 or included_units < 0:
            raise ValidationError("Usage units cannot be negative.")
        if not math.isfinite(price_per_unit) or price_per_unit < 0:
            raise ValidationError("Unit price must be nonnegative.")
        if not math.isfinite(minimum_charge) or minimum_charge < 0:
            raise ValidationError("Minimum charge must be nonnegative.")

        billable_units = max(0, units - included_units)
        calculated = billable_units * price_per_unit
        total = max(calculated, minimum_charge)

        return PricingResult(
            product.product_id,
            Strategy.USAGE_BASED,
            self.validate_price(total),
            product.currency,
            {
                "total_units": units,
                "included_units": included_units,
                "billable_units": billable_units,
                "price_per_unit": price_per_unit,
                "minimum_charge": minimum_charge,
            },
        )


@dataclass
class DemandScenario:
    """Simple demand and revenue scenario for pricing decisions."""

    potential_customers: int
    conversion_rate: float
    price: float
    variable_cost: float
    fixed_cost: float

    def evaluate(self) -> dict:
        if self.potential_customers < 0:
            raise ValidationError("Customer count cannot be negative.")

        if not 0 <= self.conversion_rate <= 1:
            raise ValidationError("Conversion rate must be between zero and one.")

        values = (self.price, self.variable_cost, self.fixed_cost)
        if any(not math.isfinite(v) or v < 0 for v in values):
            raise ValidationError("Financial inputs must be finite and nonnegative.")

        customers = math.floor(
            self.potential_customers * self.conversion_rate
        )
        revenue = customers * self.price
        variable_expense = customers * self.variable_cost
        profit = revenue - variable_expense - self.fixed_cost

        contribution = self.price - self.variable_cost
        break_even = (
            math.ceil(self.fixed_cost / contribution)
            if contribution > 0 else None
        )

        return {
            "customers": customers,
            "revenue": round(revenue, 2),
            "variable_expense": round(variable_expense, 2),
            "fixed_cost": round(self.fixed_cost, 2),
            "profit": round(profit, 2),
            "break_even_customers": break_even,
            "profitable": profit > 0,
        }


class PricingCatalog:
    """Maintains the latest approved price per product and strategy."""

    def __init__(self):
        self._results: dict[tuple[str, Strategy], PricingResult] = {}

    def publish(self, result: PricingResult):
        key = (result.product_id, result.strategy)
        self._results[key] = result

    def get(self, product_id: str, strategy: Strategy) -> Optional[PricingResult]:
        return self._results.get((product_id, strategy))

    def export_json(self) -> str:
        records = [
            result.as_dict()
            for result in self._results.values()
        ]
        return json.dumps(records, indent=2, sort_keys=True)


class PricingTests(unittest.TestCase):

    def setUp(self):
        self.product = Product(
            "P100",
            "Enterprise Analytics",
            500,
            5000,
            (1200, 1500, 1800),
        )
        self.engine = PricingEngine()

    def test_cost_plus(self):
        result = self.engine.cost_plus(self.product, 40)
        self.assertEqual(result.price, 700)

    def test_value_based(self):
        result = self.engine.value_based(self.product, 20)
        self.assertEqual(result.price, 1000)

    def test_competitive(self):
        result = self.engine.competitive(self.product)
        self.assertEqual(result.price, 1500)

    def test_freemium(self):
        result = self.engine.freemium(self.product, 999, 100, 1000)
        self.assertEqual(result.price, 999)

    def test_subscription(self):
        result = self.engine.subscription(
            self.product, 1000, BillingPeriod.ANNUAL, 20
        )
        self.assertEqual(result.price, 9600)

    def test_usage_based(self):
        result = self.engine.usage_based(
            self.product, 150, 2, included_units=50
        )
        self.assertEqual(result.price, 200)

    def test_invalid_markup(self):
        with self.assertRaises(ValidationError):
            self.engine.cost_plus(self.product, -10)

    def test_usage_minimum(self):
        result = self.engine.usage_based(
            self.product, 2, 1, minimum_charge=50
        )
        self.assertEqual(result.price, 50)

    def test_demand(self):
        scenario = DemandScenario(1000, 0.1, 100, 30, 2000)
        self.assertEqual(scenario.evaluate()["profit"], 5000)


def demonstrate():
    engine = PricingEngine()
    catalog = PricingCatalog()

    product = Product(
        product_id="SAAS-001",
        name="Business Intelligence Platform",
        unit_cost=450,
        perceived_value=5000,
        competitor_prices=(999, 1299, 1499, 1799),
    )

    results = [
        engine.cost_plus(product, 50),
        engine.value_based(product, 25),
        engine.competitive(product, -5),
        engine.freemium(product, 999, 100, 5000),
        engine.subscription(product, 1200, BillingPeriod.ANNUAL, 15),
        engine.usage_based(product, 2500, 0.8, 500, 100),
    ]

    for result in results:
        catalog.publish(result)
        print(json.dumps(result.as_dict(), indent=2))

    scenario = DemandScenario(
        potential_customers=10000,
        conversion_rate=0.08,
        price=1200,
        variable_cost=350,
        fixed_cost=250000,
    )

    print("\nDemand and profitability analysis:")
    print(json.dumps(scenario.evaluate(), indent=2))

    print("\nPricing catalog:")
    print(catalog.export_json())


if __name__ == "__main__":
    demonstrate()
    print("\nRunning validation tests...")
    unittest.main(argv=["pricing_engine.py"], exit=False)
