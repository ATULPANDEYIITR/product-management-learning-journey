#!/usr/bin/env python3
"""
Go-To-Market Strategy Engine
Scenario: B2B cybersecurity asset-exposure management SaaS in India.

Models:
- Target market segmentation
- Ideal Customer Profile (ICP)
- Market prioritization
- Positioning and competitive differentiation
- Messaging framework
- Channel selection and allocation
- Pricing and unit economics
- Launch planning
- KPI tracking and performance evaluation
- Risk management and strategy validation

Dependencies: Python 3.10+
"""

from __future__ import annotations

import json
import logging
import math
from dataclasses import dataclass, field, asdict
from datetime import date, timedelta
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("gtm_engine")


class CustomerSegment(Enum):
    STARTUP = "startup"
    MID_MARKET = "mid_market"
    ENTERPRISE = "enterprise"
    GOVERNMENT = "government"


class ChannelType(Enum):
    CONTENT = "content_marketing"
    SEARCH = "search_marketing"
    LINKEDIN = "linkedin"
    PARTNER = "channel_partnership"
    DIRECT = "direct_sales"
    WEBINAR = "webinar"


class LaunchStage(Enum):
    RESEARCH = "research"
    VALIDATION = "validation"
    PRE_LAUNCH = "pre_launch"
    LAUNCH = "launch"
    GROWTH = "growth"


@dataclass
class MarketSegment:
    name: str
    customer_count: int
    average_annual_contract: float
    problem_intensity: int
    purchase_readiness: int
    competitive_intensity: int
    accessibility: int

    def validate(self) -> None:
        if self.customer_count < 0:
            raise ValueError("Customer count cannot be negative.")

        if self.average_annual_contract < 0:
            raise ValueError("Contract value cannot be negative.")

        for value in (
            self.problem_intensity,
            self.purchase_readiness,
            self.competitive_intensity,
            self.accessibility
        ):
            if not 1 <= value <= 10:
                raise ValueError("Market scores must be between 1 and 10.")

    @property
    def market_value(self) -> float:
        return self.customer_count * self.average_annual_contract

    @property
    def attractiveness(self) -> float:
        """
        Weighted score:
        Problem intensity: 30%
        Purchase readiness: 25%
        Accessibility: 25%
        Lower competition: 20%
        """
        return (
            self.problem_intensity * 0.30
            + self.purchase_readiness * 0.25
            + self.accessibility * 0.25
            + (11 - self.competitive_intensity) * 0.20
        )


@dataclass
class IdealCustomerProfile:
    industry: str
    employee_min: int
    employee_max: int
    annual_revenue_min: float
    required_security_team: bool
    regulatory_requirements: list[str]

    def matches(self, customer: dict) -> bool:
        employees = customer.get("employees", 0)
        revenue = customer.get("annual_revenue", 0)

        return (
            self.employee_min <= employees <= self.employee_max
            and revenue >= self.annual_revenue_min
            and customer.get("industry", "").lower()
            == self.industry.lower()
            and (
                not self.required_security_team
                or customer.get("security_team", False)
            )
        )


@dataclass
class Positioning:
    category: str
    target_customer: str
    customer_problem: str
    product_solution: str
    differentiation: str
    proof_points: list[str]

    def statement(self) -> str:
        return (
            f"For {self.target_customer}, "
            f"{self.category} addresses {self.customer_problem}. "
            f"Unlike conventional alternatives, "
            f"the solution {self.differentiation}. "
            f"It delivers {self.product_solution}."
        )


@dataclass
class Message:
    audience: str
    headline: str
    value_proposition: str
    evidence: str
    call_to_action: str


@dataclass
class MarketingChannel:
    channel: ChannelType
    budget: float
    expected_leads: int
    expected_conversion_rate: float
    expected_revenue_per_customer: float
    enabled: bool = True

    def validate(self) -> None:
        if self.budget < 0 or self.expected_leads < 0:
            raise ValueError("Budget and leads cannot be negative.")

        if not 0 <= self.expected_conversion_rate <= 1:
            raise ValueError("Conversion rate must be between 0 and 1.")

    @property
    def expected_customers(self) -> float:
        return self.expected_leads * self.expected_conversion_rate

    @property
    def expected_revenue(self) -> float:
        return self.expected_customers * self.expected_revenue_per_customer

    @property
    def customer_acquisition_cost(self) -> float:
        customers = self.expected_customers
        if customers == 0:
            return math.inf
        return self.budget / customers

    @property
    def return_on_marketing_investment(self) -> float:
        if self.budget == 0:
            return math.inf if self.expected_revenue > 0 else 0
        return (
            self.expected_revenue - self.budget
        ) / self.budget


@dataclass
class PricingPlan:
    name: str
    monthly_price: float
    annual_discount: float
    onboarding_fee: float
    estimated_monthly_service_cost: float
    target_gross_margin: float

    def validate(self) -> None:
        if self.monthly_price <= 0:
            raise ValueError("Monthly price must be positive.")

        if not 0 <= self.annual_discount < 1:
            raise ValueError("Invalid annual discount.")

        if self.onboarding_fee < 0:
            raise ValueError("Onboarding fee cannot be negative.")

        if self.estimated_monthly_service_cost < 0:
            raise ValueError("Service cost cannot be negative.")

        if not 0 < self.target_gross_margin < 1:
            raise ValueError("Gross margin must be between 0 and 1.")

    @property
    def annual_contract_value(self) -> float:
        return (
            self.monthly_price * 12 * (1 - self.annual_discount)
            + self.onboarding_fee
        )

    @property
    def gross_margin(self) -> float:
        if self.monthly_price == 0:
            return 0

        return (
            self.monthly_price - self.estimated_monthly_service_cost
        ) / self.monthly_price

    @property
    def meets_margin_target(self) -> bool:
        return self.gross_margin >= self.target_gross_margin


@dataclass
class LaunchTask:
    name: str
    stage: LaunchStage
    owner: str
    due_date: date
    completed: bool = False
    dependency: Optional[str] = None


@dataclass
class LaunchPlan:
    launch_date: date
    tasks: list[LaunchTask] = field(default_factory=list)

    def add_task(self, task: LaunchTask) -> None:
        if any(existing.name == task.name for existing in self.tasks):
            raise ValueError(f"Duplicate task: {task.name}")

        self.tasks.append(task)

    def validate_dependencies(self) -> None:
        names = {task.name for task in self.tasks}

        for task in self.tasks:
            if task.dependency and task.dependency not in names:
                raise ValueError(
                    f"Unknown dependency: {task.dependency}"
                )

    def complete_task(self, name: str) -> None:
        task = next(
            (item for item in self.tasks if item.name == name),
            None
        )

        if task is None:
            raise KeyError(f"Task not found: {name}")

        if task.dependency:
            dependency = next(
                item for item in self.tasks
                if item.name == task.dependency
            )
            if not dependency.completed:
                raise ValueError(
                    f"Complete dependency first: {task.dependency}"
                )

        task.completed = True

    def progress(self) -> float:
        if not self.tasks:
            return 0.0

        completed = sum(task.completed for task in self.tasks)
        return completed / len(self.tasks) * 100

    def overdue_tasks(self, today: date) -> list[LaunchTask]:
        return [
            task for task in self.tasks
            if not task.completed and task.due_date < today
        ]


@dataclass
class KPITracker:
    impressions: int = 0
    website_visitors: int = 0
    leads: int = 0
    qualified_leads: int = 0
    opportunities: int = 0
    customers: int = 0
    revenue: float = 0
    marketing_spend: float = 0

    def validate(self) -> None:
        values = [
            self.impressions,
            self.website_visitors,
            self.leads,
            self.qualified_leads,
            self.opportunities,
            self.customers
        ]

        if any(value < 0 for value in values):
            raise ValueError("KPI counts cannot be negative.")

        if self.marketing_spend < 0 or self.revenue < 0:
            raise ValueError("Financial metrics cannot be negative.")

        if self.website_visitors > self.impressions:
            raise ValueError("Visitors cannot exceed impressions.")

        if self.leads > self.website_visitors:
            raise ValueError("Leads cannot exceed website visitors.")

        if self.qualified_leads > self.leads:
            raise ValueError("Qualified leads cannot exceed leads.")

        if self.opportunities > self.qualified_leads:
            raise ValueError("Opportunities cannot exceed qualified leads.")

        if self.customers > self.opportunities:
            raise ValueError("Customers cannot exceed opportunities.")

    @staticmethod
    def rate(numerator: int, denominator: int) -> float:
        return numerator / denominator if denominator else 0.0

    def report(self) -> dict:
        self.validate()

        return {
            "impression_to_visitor": self.rate(
                self.website_visitors, self.impressions
            ),
            "visitor_to_lead": self.rate(
                self.leads, self.website_visitors
            ),
            "lead_to_qualified": self.rate(
                self.qualified_leads, self.leads
            ),
            "opportunity_conversion": self.rate(
                self.opportunities, self.qualified_leads
            ),
            "customer_conversion": self.rate(
                self.customers, self.opportunities
            ),
            "customer_acquisition_cost": (
                self.marketing_spend / self.customers
                if self.customers else None
            ),
            "revenue": self.revenue,
            "marketing_spend": self.marketing_spend
        }


class GoToMarketEngine:
    def __init__(self, product_name: str, total_budget: float):
        if not product_name.strip():
            raise ValueError("Product name is required.")

        if total_budget <= 0:
            raise ValueError("Budget must be positive.")

        self.product_name = product_name
        self.total_budget = total_budget
        self.segments: list[MarketSegment] = []
        self.channels: list[MarketingChannel] = []
        self.messages: list[Message] = []
        self.pricing: list[PricingPlan] = []

    def add_segment(self, segment: MarketSegment) -> None:
        segment.validate()
        self.segments.append(segment)

    def rank_segments(self) -> list[MarketSegment]:
        return sorted(
            self.segments,
            key=lambda segment: segment.attractiveness,
            reverse=True
        )

    def add_channel(self, channel: MarketingChannel) -> None:
        channel.validate()
        self.channels.append(channel)

    def allocate_budget(self) -> dict:
        enabled = [c for c in self.channels if c.enabled]

        if sum(c.budget for c in enabled) > self.total_budget:
            raise ValueError("Channel allocation exceeds total budget.")

        return {
            channel.channel.value: {
                "budget": channel.budget,
                "leads": channel.expected_leads,
                "customers": round(channel.expected_customers, 2),
                "CAC": round(channel.customer_acquisition_cost, 2),
                "expected_revenue": round(channel.expected_revenue, 2),
                "marketing_roi": round(
                    channel.return_on_marketing_investment, 2
                )
            }
            for channel in enabled
        }

    def add_message(self, message: Message) -> None:
        if not all([
            message.audience,
            message.headline,
            message.value_proposition,
            message.call_to_action
        ]):
            raise ValueError("Message fields must not be empty.")

        self.messages.append(message)

    def add_pricing(self, plan: PricingPlan) -> None:
        plan.validate()
        self.pricing.append(plan)

    def validate_budget(self) -> None:
        allocated = sum(
            channel.budget
            for channel in self.channels
            if channel.enabled
        )

        if allocated > self.total_budget:
            raise ValueError(
                f"Budget exceeded by {allocated - self.total_budget:.2f}"
            )

    def generate_report(self) -> dict:
        self.validate_budget()

        return {
            "product": self.product_name,
            "total_budget": self.total_budget,
            "priority_segments": [
                {
                    "name": s.name,
                    "market_value": s.market_value,
                    "attractiveness": round(s.attractiveness, 2)
                }
                for s in self.rank_segments()
            ],
            "channel_performance": self.allocate_budget(),
            "pricing": [
                {
                    "name": p.name,
                    "monthly_price": p.monthly_price,
                    "ACV": p.annual_contract_value,
                    "gross_margin": round(p.gross_margin, 4),
                    "margin_target_met": p.meets_margin_target
                }
                for p in self.pricing
            ],
            "messaging": [asdict(m) for m in self.messages]
        }

    def export_json(self, filename: str) -> None:
        report = self.generate_report()
        path = Path(filename)

        # Restrict export to a local filename rather than accepting
        # arbitrary directory traversal paths.
        if path.name != filename or path.is_absolute():
            raise ValueError("Use a local filename for report export.")

        path.write_text(
            json.dumps(report, indent=2),
            encoding="utf-8"
        )


def build_launch_plan() -> LaunchPlan:
    launch_date = date(2027, 3, 1)

    plan = LaunchPlan(launch_date)

    tasks = [
        LaunchTask(
            "Customer interviews",
            LaunchStage.RESEARCH,
            "Product Marketing",
            date(2027, 1, 5)
        ),
        LaunchTask(
            "ICP validation",
            LaunchStage.VALIDATION,
            "Sales Strategy",
            date(2027, 1, 15),
            dependency="Customer interviews"
        ),
        LaunchTask(
            "Pilot deployment",
            LaunchStage.VALIDATION,
            "Engineering",
            date(2027, 1, 30),
            dependency="ICP validation"
        ),
        LaunchTask(
            "Positioning and messaging",
            LaunchStage.PRE_LAUNCH,
            "Marketing",
            date(2027, 2, 5),
            dependency="ICP validation"
        ),
        LaunchTask(
            "Sales enablement",
            LaunchStage.PRE_LAUNCH,
            "Sales Operations",
            date(2027, 2, 15),
            dependency="Pilot deployment"
        ),
        LaunchTask(
            "Public launch",
            LaunchStage.LAUNCH,
            "Marketing",
            launch_date,
            dependency="Sales enablement"
        ),
        LaunchTask(
            "Performance optimization",
            LaunchStage.GROWTH,
            "Growth Team",
            date(2027, 3, 31),
            dependency="Public launch"
        )
    ]

    for task in tasks:
        plan.add_task(task)

    plan.validate_dependencies()
    return plan


def main() -> None:
    engine = GoToMarketEngine(
        product_name="SentinelSphere",
        total_budget=2_000_000
    )

    # Market segmentation.
    engine.add_segment(MarketSegment(
        "Indian Mid-Market Technology Companies",
        12000, 450000, 9, 8, 6, 9
    ))

    engine.add_segment(MarketSegment(
        "Large Enterprises",
        2500, 1800000, 9, 7, 8, 6
    ))

    engine.add_segment(MarketSegment(
        "Technology Startups",
        18000, 150000, 7, 7, 7, 9
    ))

    engine.add_segment(MarketSegment(
        "Government Organizations",
        1500, 2500000, 9, 5, 8, 4
    ))

    # Positioning.
    positioning = Positioning(
        category="Cloud Security and Attack Surface Management",
        target_customer="Indian mid-market technology companies",
        customer_problem="limited visibility into exposed digital assets",
        product_solution="continuous asset discovery and prioritized risk visibility",
        differentiation="combines asset inventory with actionable exposure intelligence",
        proof_points=[
            "Measured asset discovery coverage",
            "Documented remediation time",
            "Validated security assessment results"
        ]
    )

    engine.add_message(Message(
        audience="CISOs and security leaders",
        headline="Know what is exposed before attackers find it.",
        value_proposition=positioning.statement(),
        evidence="Demonstrated asset discovery coverage and pilot results",
        call_to_action="Request a security exposure assessment"
    ))

    engine.add_message(Message(
        audience="CFOs and technology executives",
        headline="Improve security visibility with predictable costs.",
        value_proposition=(
            "Prioritize exposure management without expanding "
            "operational complexity."
        ),
        evidence="Transparent annual pricing and measurable pilot outcomes",
        call_to_action="Schedule an executive demonstration"
    ))

    # Channel planning.
    engine.add_channel(MarketingChannel(
        ChannelType.LINKEDIN,
        400000, 800, 0.025, 450000
    ))

    engine.add_channel(MarketingChannel(
        ChannelType.CONTENT,
        250000, 500, 0.03, 450000
    ))

    engine.add_channel(MarketingChannel(
        ChannelType.PARTNER,
        450000, 300, 0.08, 450000
    ))

    engine.add_channel(MarketingChannel(
        ChannelType.DIRECT,
        500000, 200, 0.12, 450000
    ))

    engine.add_channel(MarketingChannel(
        ChannelType.WEBINAR,
        200000, 400, 0.04, 450000
    ))

    engine.add_channel(MarketingChannel(
        ChannelType.SEARCH,
        200000, 600, 0.02, 450000
    ))

    # Pricing architecture.
    engine.add_pricing(PricingPlan(
        "Professional",
        25000,
        0.10,
        50000,
        9000,
        0.60
    ))

    engine.add_pricing(PricingPlan(
        "Business",
        45000,
        0.12,
        100000,
        14000,
        0.65
    ))

    engine.add_pricing(PricingPlan(
        "Enterprise",
        120000,
        0.15,
        250000,
        36000,
        0.65
    ))

    print("\nGO-TO-MARKET STRATEGY")
    print("=" * 65)

    print("\n1. PRIORITY MARKET SEGMENTS")

    for segment in engine.rank_segments():
        print(
            f"{segment.name}: "
            f"Attractiveness={segment.attractiveness:.2f}/10, "
            f"Market value=INR {segment.market_value:,.0f}"
        )

    print("\n2. POSITIONING")
    print(positioning.statement())

    print("\n3. MARKETING CHANNEL ALLOCATION")

    for channel, metrics in engine.allocate_budget().items():
        print(f"\n{channel}")
        for key, value in metrics.items():
            print(f"  {key}: {value}")

    print("\n4. PRICING")

    for plan in engine.pricing:
        print(
            f"{plan.name}: INR {plan.monthly_price:,.0f}/month, "
            f"ACV=INR {plan.annual_contract_value:,.0f}, "
            f"Gross margin={plan.gross_margin:.1%}, "
            f"Target met={plan.meets_margin_target}"
        )

    print("\n5. LAUNCH PLAN")

    launch = build_launch_plan()

    for task in launch.tasks:
        print(
            f"{task.due_date} | {task.stage.value} | "
            f"{task.owner} | {task.name}"
        )

    print(f"Launch plan progress: {launch.progress():.1f}%")

    print("\n6. KPI EVALUATION")

    kpis = KPITracker(
        impressions=250000,
        website_visitors=15000,
        leads=1200,
        qualified_leads=360,
        opportunities=120,
        customers=24,
        revenue=10_800_000,
        marketing_spend=2_000_000
    )

    for metric, value in kpis.report().items():
        print(f"{metric}: {value}")

    print("\n7. REPORT EXPORT")

    engine.export_json("gtm_strategy_report.json")
    print("Report saved to gtm_strategy_report.json")


if __name__ == "__main__":
    main()
