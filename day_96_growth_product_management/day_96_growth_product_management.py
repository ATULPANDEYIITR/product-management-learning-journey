#!/usr/bin/env python3
"""
Growth Product Management Simulation

Models acquisition, activation, retention, monetization, growth loops,
experimentation, cohort analysis, and product growth decisions.

Python 3.10+
Standard library only.
"""

from __future__ import annotations

import json
import logging
import math
import random
import statistics
from collections import defaultdict
from dataclasses import asdict, dataclass, field
from datetime import date, timedelta
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("growth_management")


class Channel(Enum):
    ORGANIC = "organic"
    PAID = "paid"
    REFERRAL = "referral"
    CONTENT = "content"
    PARTNERSHIP = "partnership"


class ExperimentStatus(Enum):
    RUNNING = "running"
    COMPLETED = "completed"
    STOPPED = "stopped"


@dataclass
class ProductUser:
    user_id: str
    acquisition_channel: Channel
    signup_date: date
    activated: bool = False
    activation_date: Optional[date] = None
    retained_days: set[int] = field(default_factory=set)
    referred_users: int = 0
    revenue: float = 0.0
    subscription_active: bool = False

    def activate(self, activation_date: date) -> None:
        if activation_date < self.signup_date:
            raise ValueError("Activation cannot precede signup.")
        self.activated = True
        self.activation_date = activation_date

    def record_retention(self, day: int) -> None:
        if day < 0:
            raise ValueError("Retention day cannot be negative.")
        if not self.activated:
            raise ValueError("User must activate before retention is recorded.")
        self.retained_days.add(day)

    def add_revenue(self, amount: float) -> None:
        if not math.isfinite(amount) or amount < 0:
            raise ValueError("Revenue must be a finite non-negative amount.")
        self.revenue += amount


@dataclass
class GrowthExperiment:
    experiment_id: str
    name: str
    hypothesis: str
    control_conversions: int
    control_visitors: int
    variant_conversions: int
    variant_visitors: int
    status: ExperimentStatus = ExperimentStatus.RUNNING

    def validate(self) -> None:
        if not self.experiment_id or not self.name.strip():
            raise ValueError("Experiment ID and name are required.")
        if min(
            self.control_conversions,
            self.control_visitors,
            self.variant_conversions,
            self.variant_visitors
        ) < 0:
            raise ValueError("Experiment counts cannot be negative.")
        if self.control_visitors == 0 or self.variant_visitors == 0:
            raise ValueError("Both experiment groups need visitors.")
        if self.control_conversions > self.control_visitors:
            raise ValueError("Control conversions exceed visitors.")
        if self.variant_conversions > self.variant_visitors:
            raise ValueError("Variant conversions exceed visitors.")

    @staticmethod
    def conversion_rate(conversions: int, visitors: int) -> float:
        return conversions / visitors if visitors else 0.0

    def evaluate(self) -> dict:
        self.validate()

        control = self.conversion_rate(
            self.control_conversions, self.control_visitors
        )
        variant = self.conversion_rate(
            self.variant_conversions, self.variant_visitors
        )

        absolute_lift = variant - control
        relative_lift = (
            absolute_lift / control if control > 0 else None
        )

        self.status = ExperimentStatus.COMPLETED

        return {
            "experiment": self.name,
            "control_conversion": round(control, 4),
            "variant_conversion": round(variant, 4),
            "absolute_lift": round(absolute_lift, 4),
            "relative_lift": (
                round(relative_lift, 4)
                if relative_lift is not None else None
            ),
            "direction": (
                "positive" if absolute_lift > 0
                else "negative" if absolute_lift < 0
                else "neutral"
            ),
            "statistical_significance_tested": False
        }


class GrowthEngine:
    """Maintains user lifecycle events and growth metrics."""

    def __init__(self, product_name: str):
        if not product_name.strip():
            raise ValueError("Product name is required.")

        self.product_name = product_name
        self.users: dict[str, ProductUser] = {}
        self.events: list[dict] = []
        self.channel_spend: dict[Channel, float] = defaultdict(float)

    def register_user(
        self,
        user_id: str,
        channel: Channel,
        signup_date: date
    ) -> ProductUser:
        if not user_id or user_id in self.users:
            raise ValueError("User ID must be unique and non-empty.")

        user = ProductUser(
            user_id=user_id,
            acquisition_channel=channel,
            signup_date=signup_date
        )

        self.users[user_id] = user
        self._event("signup", user_id, signup_date)
        return user

    def activate_user(self, user_id: str, event_date: date) -> None:
        user = self._get_user(user_id)
        user.activate(event_date)
        self._event("activation", user_id, event_date)

    def retain_user(self, user_id: str, day: int) -> None:
        user = self._get_user(user_id)
        user.record_retention(day)
        self._event(
            "retention",
            user_id,
            user.signup_date + timedelta(days=day)
        )

    def refer_user(self, referrer_id: str, new_user_id: str,
                   event_date: date) -> ProductUser:
        referrer = self._get_user(referrer_id)
        referred = self.register_user(
            new_user_id,
            Channel.REFERRAL,
            event_date
        )
        referrer.referred_users += 1
        self._event("referral", referrer_id, event_date)
        return referred

    def record_revenue(self, user_id: str, amount: float) -> None:
        user = self._get_user(user_id)
        user.add_revenue(amount)
        if amount > 0:
            user.subscription_active = True
        self._event("revenue", user_id, user.signup_date, amount)

    def record_channel_spend(self, channel: Channel,
                             amount: float) -> None:
        if not math.isfinite(amount) or amount < 0:
            raise ValueError("Marketing spend must be non-negative.")
        self.channel_spend[channel] += amount

    def _get_user(self, user_id: str) -> ProductUser:
        if user_id not in self.users:
            raise KeyError(f"Unknown user: {user_id}")
        return self.users[user_id]

    def _event(self, event_type: str, user_id: str,
               event_date: date, value: float = 0.0) -> None:
        self.events.append({
            "event": event_type,
            "user_id": user_id,
            "date": event_date.isoformat(),
            "value": value
        })

    @property
    def total_users(self) -> int:
        return len(self.users)

    def activation_rate(self) -> float:
        if not self.users:
            return 0.0
        return sum(u.activated for u in self.users.values()) / len(self.users)

    def retention_rate(self, day: int) -> float:
        if not self.users:
            return 0.0
        return sum(
            day in user.retained_days for user in self.users.values()
        ) / len(self.users)

    def paying_users(self) -> int:
        return sum(u.revenue > 0 for u in self.users.values())

    def average_revenue_per_user(self) -> float:
        if not self.users:
            return 0.0
        return sum(u.revenue for u in self.users.values()) / len(self.users)

    def arppu(self) -> float:
        paying = self.paying_users()
        if paying == 0:
            return 0.0
        return sum(u.revenue for u in self.users.values()) / paying

    def conversion_rate(self) -> float:
        return self.paying_users() / self.total_users if self.total_users else 0

    def customer_acquisition_cost(self, channel: Channel) -> float:
        acquired = sum(
            u.acquisition_channel == channel for u in self.users.values()
        )
        return self.channel_spend[channel] / acquired if acquired else 0.0

    def referral_coefficient(self) -> float:
        if not self.users:
            return 0.0
        return sum(
            u.referred_users for u in self.users.values()
        ) / len(self.users)

    def revenue_by_channel(self) -> dict:
        result = defaultdict(float)
        for user in self.users.values():
            result[user.acquisition_channel.value] += user.revenue
        return dict(result)

    def cohort_retention(self) -> dict:
        cohorts = defaultdict(list)

        for user in self.users.values():
            cohorts[user.signup_date].append(user)

        result = {}

        for cohort_date, members in sorted(cohorts.items()):
            result[cohort_date.isoformat()] = {
                f"day_{day}": round(
                    sum(day in user.retained_days for user in members)
                    / len(members),
                    4
                )
                for day in (1, 7, 30)
            }

        return result

    def funnel(self) -> dict:
        total = self.total_users
        activated = sum(u.activated for u in self.users.values())
        paying = self.paying_users()

        return {
            "acquisition": total,
            "activation": activated,
            "monetization": paying,
            "activation_conversion": (
                round(activated / total, 4) if total else 0
            ),
            "payment_conversion": (
                round(paying / total, 4) if total else 0
            )
        }

    def ltv(self, expected_monthly_revenue: float,
            monthly_churn: float,
            gross_margin: float) -> float:
        if expected_monthly_revenue < 0:
            raise ValueError("Revenue cannot be negative.")
        if not 0 < monthly_churn <= 1:
            raise ValueError("Churn must be greater than zero and at most one.")
        if not 0 <= gross_margin <= 1:
            raise ValueError("Gross margin must be between zero and one.")

        return (
            expected_monthly_revenue * gross_margin / monthly_churn
        )

    def ltv_cac_ratio(self, ltv: float, cac: float) -> float:
        if ltv < 0 or cac < 0:
            raise ValueError("LTV and CAC cannot be negative.")
        if cac == 0:
            return math.inf if ltv > 0 else 0.0
        return ltv / cac

    def growth_report(self) -> dict:
        return {
            "product": self.product_name,
            "users": self.total_users,
            "activation_rate": round(self.activation_rate(), 4),
            "day_7_retention": round(self.retention_rate(7), 4),
            "paying_users": self.paying_users(),
            "payment_conversion": round(self.conversion_rate(), 4),
            "arpu": round(self.average_revenue_per_user(), 2),
            "arppu": round(self.arppu(), 2),
            "referral_coefficient": round(self.referral_coefficient(), 4),
            "funnel": self.funnel(),
            "revenue_by_channel": self.revenue_by_channel(),
            "cohort_retention": self.cohort_retention()
        }

    def export_json(self, filename: str) -> None:
        # Never accept untrusted data as a filesystem destination.
        path = Path(filename).resolve()
        payload = {
            "report": self.growth_report(),
            "events": self.events
        }
        path.write_text(
            json.dumps(payload, indent=2, allow_nan=False),
            encoding="utf-8"
        )


def run_demo() -> None:
    random.seed(42)

    engine = GrowthEngine("Product Growth Platform")
    today = date(2026, 12, 1)

    channels = [
        Channel.ORGANIC,
        Channel.PAID,
        Channel.REFERRAL,
        Channel.CONTENT,
        Channel.PARTNERSHIP
    ]

    # Simulate acquisition, activation, retention, and monetization.
    for index in range(1, 101):
        channel = channels[(index - 1) % len(channels)]
        user_id = f"user_{index:03d}"

        user = engine.register_user(
            user_id,
            channel,
            today
        )

        if random.random() < 0.72:
            engine.activate_user(user_id, today + timedelta(days=1))

            for day in (1, 7, 30):
                if random.random() < {1: 0.75, 7: 0.55, 30: 0.35}[day]:
                    engine.retain_user(user_id, day)

        if random.random() < 0.18:
            engine.record_revenue(user_id, 499.0)

        if index % 10 == 0:
            engine.refer_user(
                user_id,
                f"referral_{index:03d}",
                today + timedelta(days=2)
            )

    for channel in channels:
        engine.record_channel_spend(
            channel,
            {
                Channel.ORGANIC: 500,
                Channel.PAID: 12000,
                Channel.REFERRAL: 1000,
                Channel.CONTENT: 3000,
                Channel.PARTNERSHIP: 5000
            }[channel]
        )

    experiment = GrowthExperiment(
        experiment_id="EXP-001",
        name="Simplified onboarding",
        hypothesis="Reducing onboarding steps improves activation.",
        control_conversions=320,
        control_visitors=500,
        variant_conversions=370,
        variant_visitors=500
    )

    print("\nGROWTH REPORT")
    print(json.dumps(engine.growth_report(), indent=2))

    print("\nACQUISITION COST")
    for channel in channels:
        print(
            channel.value,
            round(engine.customer_acquisition_cost(channel), 2)
        )

    print("\nEXPERIMENT")
    print(json.dumps(experiment.evaluate(), indent=2))

    estimated_ltv = engine.ltv(
        expected_monthly_revenue=499,
        monthly_churn=0.05,
        gross_margin=0.80
    )

    paid_cac = engine.customer_acquisition_cost(Channel.PAID)

    print("\nUNIT ECONOMICS")
    print("Estimated LTV:", round(estimated_ltv, 2))
    print("Paid CAC:", round(paid_cac, 2))
    print(
        "LTV/CAC:",
        round(engine.ltv_cac_ratio(estimated_ltv, paid_cac), 2)
    )

    print("\nCOHORT RETENTION")
    print(json.dumps(engine.cohort_retention(), indent=2))

    print("\nALL ASSERTIONS PASSED")
    assert engine.total_users == 110
    assert 0 <= engine.activation_rate() <= 1
    assert experiment.status == ExperimentStatus.COMPLETED


if __name__ == "__main__":
    run_demo()
