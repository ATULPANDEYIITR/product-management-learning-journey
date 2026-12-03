#!/usr/bin/env python3
"""
Product Marketing Management System

Models:
- Product positioning and messaging
- Customer personas and segmentation
- Market segmentation
- Campaign planning and execution
- Channel allocation
- Marketing performance measurement
- Conversion funnel analysis
- Budget management
- Experiment evaluation
- Campaign optimization
"""

from __future__ import annotations

import json
import logging
import statistics
from dataclasses import dataclass, field, asdict
from datetime import date, datetime
from enum import Enum
from pathlib import Path
from typing import Optional
from collections import defaultdict


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s"
)

logger = logging.getLogger("product_marketing")


class MarketingError(Exception):
    """Base exception for marketing operations."""


class ValidationError(MarketingError):
    """Raised when marketing data is invalid."""


class BudgetExceededError(MarketingError):
    """Raised when campaign expenditure exceeds its budget."""


class CampaignStatus(Enum):
    DRAFT = "draft"
    APPROVED = "approved"
    ACTIVE = "active"
    PAUSED = "paused"
    COMPLETED = "completed"


class Channel(Enum):
    EMAIL = "email"
    SOCIAL = "social"
    SEARCH = "search"
    CONTENT = "content"
    WEBINAR = "webinar"


@dataclass(frozen=True)
class Persona:
    persona_id: str
    name: str
    industry: str
    job_role: str
    company_size: str
    primary_pain_point: str
    purchasing_motivation: str
    preferred_channel: Channel

    def __post_init__(self):
        if not self.persona_id or not self.name:
            raise ValidationError("Persona ID and name are required.")

        if not self.primary_pain_point:
            raise ValidationError("A primary pain point is required.")


@dataclass
class Customer:
    customer_id: str
    name: str
    email: str
    industry: str
    company_size: str
    annual_revenue: float
    persona_id: str
    engagement_score: float = 0.0

    def validate(self):
        if not self.customer_id:
            raise ValidationError("Customer ID is required.")

        if "@" not in self.email:
            raise ValidationError("Invalid customer email.")

        if self.annual_revenue < 0:
            raise ValidationError("Revenue cannot be negative.")

        if not 0 <= self.engagement_score <= 100:
            raise ValidationError("Engagement must be between 0 and 100.")


@dataclass(frozen=True)
class Product:
    product_id: str
    name: str
    category: str
    value_proposition: str
    differentiator: str
    price: float

    def __post_init__(self):
        if self.price < 0:
            raise ValidationError("Product price cannot be negative.")

        if not self.value_proposition:
            raise ValidationError("Value proposition is required.")


@dataclass
class MarketingMessage:
    message_id: str
    product_id: str
    persona_id: str
    headline: str
    core_message: str
    call_to_action: str
    proof_point: str

    def validate(self):
        fields = [
            self.headline,
            self.core_message,
            self.call_to_action,
            self.proof_point
        ]

        if not all(value.strip() for value in fields):
            raise ValidationError("Marketing message fields cannot be empty.")


@dataclass
class Campaign:
    campaign_id: str
    name: str
    product_id: str
    persona_id: str
    message_id: str
    channels: list[Channel]
    budget: float
    start_date: date
    end_date: date
    status: CampaignStatus = CampaignStatus.DRAFT
    spent: float = 0.0
    impressions: int = 0
    clicks: int = 0
    leads: int = 0
    conversions: int = 0
    revenue: float = 0.0

    def validate(self):
        if self.budget <= 0:
            raise ValidationError("Campaign budget must be positive.")

        if self.end_date < self.start_date:
            raise ValidationError("Campaign end date precedes start date.")

        if not self.channels:
            raise ValidationError("At least one channel is required.")

        if len(set(self.channels)) != len(self.channels):
            raise ValidationError("Duplicate campaign channels.")

    def allocate_spend(self, amount: float):
        if amount <= 0:
            raise ValidationError("Spend must be positive.")

        if self.spent + amount > self.budget:
            raise BudgetExceededError(
                f"Budget exceeded: {self.spent + amount:.2f} "
                f"> {self.budget:.2f}"
            )

        self.spent += amount

    def record_performance(
        self,
        impressions: int,
        clicks: int,
        leads: int,
        conversions: int,
        revenue: float
    ):
        if min(impressions, clicks, leads, conversions) < 0:
            raise ValidationError("Performance counts cannot be negative.")

        if clicks > impressions:
            raise ValidationError("Clicks cannot exceed impressions.")

        if leads > clicks:
            raise ValidationError("Leads cannot exceed clicks.")

        if conversions > leads:
            raise ValidationError("Conversions cannot exceed leads.")

        if revenue < 0:
            raise ValidationError("Revenue cannot be negative.")

        self.impressions += impressions
        self.clicks += clicks
        self.leads += leads
        self.conversions += conversions
        self.revenue += revenue

    def metrics(self) -> dict:
        return {
            "ctr": self.clicks / self.impressions
            if self.impressions else 0.0,

            "lead_rate": self.leads / self.clicks
            if self.clicks else 0.0,

            "conversion_rate": self.conversions / self.leads
            if self.leads else 0.0,

            "cpc": self.spent / self.clicks
            if self.clicks else 0.0,

            "cpa": self.spent / self.conversions
            if self.conversions else 0.0,

            "roas": self.revenue / self.spent
            if self.spent else 0.0,

            "budget_utilization": self.spent / self.budget
        }


class ProductMarketingSystem:
    def __init__(self):
        self.products: dict[str, Product] = {}
        self.personas: dict[str, Persona] = {}
        self.customers: dict[str, Customer] = {}
        self.messages: dict[str, MarketingMessage] = {}
        self.campaigns: dict[str, Campaign] = {}

    def add_product(self, product: Product):
        if product.product_id in self.products:
            raise ValidationError("Duplicate product ID.")

        self.products[product.product_id] = product

    def add_persona(self, persona: Persona):
        if persona.persona_id in self.personas:
            raise ValidationError("Duplicate persona ID.")

        self.personas[persona.persona_id] = persona

    def add_customer(self, customer: Customer):
        customer.validate()

        if customer.customer_id in self.customers:
            raise ValidationError("Duplicate customer ID.")

        if customer.persona_id not in self.personas:
            raise ValidationError("Unknown customer persona.")

        self.customers[customer.customer_id] = customer

    def segment_customers(self) -> dict[str, list[Customer]]:
        segments = defaultdict(list)

        for customer in self.customers.values():
            if customer.engagement_score >= 75:
                segment = "high_engagement"
            elif customer.engagement_score >= 40:
                segment = "medium_engagement"
            else:
                segment = "low_engagement"

            segments[segment].append(customer)

        return dict(segments)

    def create_message(self, message: MarketingMessage):
        if message.product_id not in self.products:
            raise ValidationError("Unknown product.")

        if message.persona_id not in self.personas:
            raise ValidationError("Unknown persona.")

        message.validate()
        self.messages[message.message_id] = message

    def create_campaign(self, campaign: Campaign):
        campaign.validate()

        if campaign.product_id not in self.products:
            raise ValidationError("Unknown product.")

        if campaign.persona_id not in self.personas:
            raise ValidationError("Unknown persona.")

        message = self.messages.get(campaign.message_id)

        if message is None:
            raise ValidationError("Unknown marketing message.")

        if message.product_id != campaign.product_id:
            raise ValidationError("Message product mismatch.")

        if message.persona_id != campaign.persona_id:
            raise ValidationError("Message persona mismatch.")

        if campaign.campaign_id in self.campaigns:
            raise ValidationError("Duplicate campaign ID.")

        self.campaigns[campaign.campaign_id] = campaign

    def change_status(
        self,
        campaign_id: str,
        new_status: CampaignStatus
    ):
        campaign = self.campaigns[campaign_id]

        transitions = {
            CampaignStatus.DRAFT: {CampaignStatus.APPROVED},
            CampaignStatus.APPROVED: {CampaignStatus.ACTIVE},
            CampaignStatus.ACTIVE: {
                CampaignStatus.PAUSED,
                CampaignStatus.COMPLETED
            },
            CampaignStatus.PAUSED: {
                CampaignStatus.ACTIVE,
                CampaignStatus.COMPLETED
            },
            CampaignStatus.COMPLETED: set()
        }

        if new_status not in transitions[campaign.status]:
            raise ValidationError(
                f"Invalid transition: {campaign.status.value} "
                f"to {new_status.value}"
            )

        campaign.status = new_status

    def campaign_report(self, campaign_id: str) -> dict:
        campaign = self.campaigns[campaign_id]

        return {
            "campaign": campaign.name,
            "status": campaign.status.value,
            "budget": campaign.budget,
            "spent": campaign.spent,
            "remaining_budget": campaign.budget - campaign.spent,
            "performance": campaign.metrics()
        }

    def persona_performance(self) -> dict:
        results = defaultdict(
            lambda: {
                "campaigns": 0,
                "leads": 0,
                "conversions": 0,
                "revenue": 0.0,
                "spend": 0.0
            }
        )

        for campaign in self.campaigns.values():
            result = results[campaign.persona_id]
            result["campaigns"] += 1
            result["leads"] += campaign.leads
            result["conversions"] += campaign.conversions
            result["revenue"] += campaign.revenue
            result["spend"] += campaign.spent

        return dict(results)

    def optimize_campaigns(self) -> list[dict]:
        recommendations = []

        for campaign in self.campaigns.values():
            metrics = campaign.metrics()

            if campaign.impressions == 0:
                recommendation = "Collect initial impressions."
            elif metrics["ctr"] < 0.02:
                recommendation = "Review audience targeting and messaging."
            elif metrics["conversion_rate"] < 0.10:
                recommendation = "Improve landing page and offer relevance."
            elif metrics["roas"] < 1:
                recommendation = "Investigate acquisition economics."
            else:
                recommendation = "Performance meets configured thresholds."

            recommendations.append({
                "campaign_id": campaign.campaign_id,
                "recommendation": recommendation
            })

        return recommendations

    def export_report(self, filename: str):
        report = {
            "generated_at": datetime.now().isoformat(),
            "campaigns": [
                self.campaign_report(campaign_id)
                for campaign_id in self.campaigns
            ],
            "segments": {
                name: len(customers)
                for name, customers in self.segment_customers().items()
            },
            "persona_performance": self.persona_performance(),
            "optimization": self.optimize_campaigns()
        }

        path = Path(filename)

        # Prevent accidental export to an existing directory.
        if path.exists() and path.is_dir():
            raise ValidationError("Export destination is a directory.")

        path.write_text(
            json.dumps(report, indent=2),
            encoding="utf-8"
        )


def run_example():
    system = ProductMarketingSystem()

    product = Product(
        product_id="PROD-001",
        name="Enterprise Cloud Analytics",
        category="Enterprise Software",
        value_proposition="Reliable analytics for distributed enterprises.",
        differentiator="Centralized analytics with governance controls.",
        price=120000.00
    )

    persona = Persona(
        persona_id="PER-001",
        name="Enterprise IT Director",
        industry="Information Technology",
        job_role="IT Director",
        company_size="Large Enterprise",
        primary_pain_point="Fragmented reporting systems",
        purchasing_motivation="Operational visibility and cost control",
        preferred_channel=Channel.WEBINAR
    )

    system.add_product(product)
    system.add_persona(persona)

    customer = Customer(
        customer_id="CUS-001",
        name="Northstar Technologies",
        email="buyer@northstar.example",
        industry="Technology",
        company_size="Large",
        annual_revenue=50000000,
        persona_id="PER-001",
        engagement_score=85
    )

    system.add_customer(customer)

    message = MarketingMessage(
        message_id="MSG-001",
        product_id="PROD-001",
        persona_id="PER-001",
        headline="Make enterprise analytics more reliable",
        core_message="Consolidate operational reporting.",
        call_to_action="Request a product demonstration",
        proof_point="Centralized governance and reporting."
    )

    system.create_message(message)

    campaign = Campaign(
        campaign_id="CAM-001",
        name="Enterprise Analytics Launch",
        product_id="PROD-001",
        persona_id="PER-001",
        message_id="MSG-001",
        channels=[Channel.EMAIL, Channel.WEBINAR, Channel.CONTENT],
        budget=50000,
        start_date=date(2026, 12, 1),
        end_date=date(2027, 1, 31)
    )

    system.create_campaign(campaign)

    system.change_status("CAM-001", CampaignStatus.APPROVED)
    system.change_status("CAM-001", CampaignStatus.ACTIVE)

    campaign.allocate_spend(12000)

    campaign.record_performance(
        impressions=50000,
        clicks=2500,
        leads=400,
        conversions=40,
        revenue=160000
    )

    print("\nPRODUCT MARKETING REPORT")
    print(json.dumps(
        system.campaign_report("CAM-001"),
        indent=2
    ))

    print("\nCUSTOMER SEGMENTS")
    for segment, customers in system.segment_customers().items():
        print(segment, len(customers))

    print("\nOPTIMIZATION")
    print(system.optimize_campaigns())

    # Verify important business rules.
    assert campaign.metrics()["ctr"] == 0.05
    assert campaign.metrics()["conversion_rate"] == 0.10
    assert campaign.metrics()["roas"] > 1

    try:
        campaign.allocate_spend(50000)
    except BudgetExceededError as error:
        logger.warning("Expected budget validation: %s", error)

    try:
        system.change_status("CAM-001", CampaignStatus.DRAFT)
    except ValidationError as error:
        logger.warning("Expected workflow validation: %s", error)

    system.export_report("product_marketing_report.json")
    logger.info("Report exported successfully.")


if __name__ == "__main__":
    run_example()
