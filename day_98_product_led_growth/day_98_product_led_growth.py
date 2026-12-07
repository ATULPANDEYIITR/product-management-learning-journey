from __future__ import annotations

import json
import logging
import statistics
import uuid
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass, field
from datetime import datetime, timedelta, timezone
from enum import Enum
from pathlib import Path
from typing import Any


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s",
)
logger = logging.getLogger("product_led_growth")


class PlanType(str, Enum):
    FREE = "free"
    TRIAL = "trial"
    PAID = "paid"
    ENTERPRISE = "enterprise"


class SubscriptionStatus(str, Enum):
    NONE = "none"
    TRIALING = "trialing"
    ACTIVE = "active"
    CANCELLED = "cancelled"
    EXPIRED = "expired"


class EventType(str, Enum):
    SIGNUP = "signup"
    ONBOARDING_STARTED = "onboarding_started"
    ONBOARDING_COMPLETED = "onboarding_completed"
    ACTIVATION = "activation"
    FEATURE_USED = "feature_used"
    INVITATION_SENT = "invitation_sent"
    UPGRADE = "upgrade"
    DOWNGRADE = "downgrade"
    CANCELLATION = "cancellation"
    REFERRAL = "referral"


@dataclass
class ProductEvent:
    event_id: str
    user_id: str
    event_type: EventType
    timestamp: datetime
    properties: dict[str, Any] = field(default_factory=dict)


@dataclass
class User:
    user_id: str
    email: str
    created_at: datetime
    plan: PlanType = PlanType.FREE
    subscription_status: SubscriptionStatus = SubscriptionStatus.NONE
    trial_end: datetime | None = None
    activated_at: datetime | None = None
    last_active: datetime | None = None
    features_used: set[str] = field(default_factory=set)
    invitations_sent: int = 0
    referred_by: str | None = None
    monthly_usage: int = 0


@dataclass
class GrowthMetrics:
    signups: int
    activated_users: int
    paying_users: int
    trial_users: int
    conversion_rate: float
    activation_rate: float
    trial_conversion_rate: float
    average_revenue_per_user: float
    monthly_recurring_revenue: float
    churn_rate: float
    referral_rate: float


class ValidationError(Exception):
    pass


class BusinessRuleError(Exception):
    pass


class ProductGrowthEngine:
    """
    Product-led growth simulation.

    Models:
    - Free and freemium acquisition.
    - Time-limited free trials.
    - Activation milestones.
    - Self-service upgrades.
    - Usage-based expansion.
    - Product analytics.
    - Referrals and retention.
    """

    PRICES = {
        PlanType.FREE: 0.0,
        PlanType.TRIAL: 0.0,
        PlanType.PAID: 49.0,
        PlanType.ENTERPRISE: 199.0,
    }

    FEATURE_LIMITS = {
        PlanType.FREE: 3,
        PlanType.TRIAL: 20,
        PlanType.PAID: 100,
        PlanType.ENTERPRISE: 1000,
    }

    ACTIVATION_FEATURES = {
        "project_created",
        "first_report_generated",
        "first_collaborator_invited",
    }

    def __init__(self, trial_days: int = 14):
        if not 1 <= trial_days <= 90:
            raise ValidationError("Trial duration must be between 1 and 90 days.")

        self.trial_days = trial_days
        self.users: dict[str, User] = {}
        self.events: list[ProductEvent] = []
        self.event_ids: set[str] = set()
        self.monthly_revenue = 0.0

    @staticmethod
    def validate_email(email: str) -> None:
        if not isinstance(email, str) or len(email) > 254:
            raise ValidationError("Invalid email address.")

        local, separator, domain = email.partition("@")

        if (
            not separator
            or not local
            or not domain
            or "." not in domain
            or any(character.isspace() for character in email)
        ):
            raise ValidationError("Invalid email address.")

    def record_event(
        self,
        user_id: str,
        event_type: EventType,
        now: datetime,
        properties: dict[str, Any] | None = None,
    ) -> ProductEvent:
        if user_id not in self.users:
            raise ValidationError("Unknown user.")

        if now.tzinfo is None:
            raise ValidationError("Timestamps must include a timezone.")

        event = ProductEvent(
            event_id=str(uuid.uuid4()),
            user_id=user_id,
            event_type=event_type,
            timestamp=now,
            properties=properties or {},
        )

        self.events.append(event)
        self.event_ids.add(event.event_id)
        return event

    def signup(
        self,
        email: str,
        now: datetime,
        start_trial: bool = False,
        referred_by: str | None = None,
    ) -> User:
        self.validate_email(email)

        if now.tzinfo is None:
            raise ValidationError("Timezone-aware timestamp required.")

        if any(user.email.lower() == email.lower() for user in self.users.values()):
            raise BusinessRuleError("An account already exists for this email.")

        if referred_by is not None and referred_by not in self.users:
            raise ValidationError("Referral source does not exist.")

        user_id = str(uuid.uuid4())

        user = User(
            user_id=user_id,
            email=email,
            created_at=now,
            plan=PlanType.TRIAL if start_trial else PlanType.FREE,
            subscription_status=(
                SubscriptionStatus.TRIALING
                if start_trial
                else SubscriptionStatus.NONE
            ),
            trial_end=(
                now + timedelta(days=self.trial_days)
                if start_trial
                else None
            ),
            referred_by=referred_by,
            last_active=now,
        )

        self.users[user_id] = user

        self.record_event(user_id, EventType.SIGNUP, now)

        if start_trial:
            self.record_event(
                user_id,
                EventType.ONBOARDING_STARTED,
                now,
                {"acquisition_model": "free_trial"},
            )

        if referred_by:
            self.record_event(
                user_id,
                EventType.REFERRAL,
                now,
                {"referrer_id": referred_by},
            )

        return user

    def complete_onboarding(
        self,
        user_id: str,
        now: datetime,
    ) -> None:
        user = self._get_user(user_id)
        user.last_active = now

        self.record_event(
            user_id,
            EventType.ONBOARDING_COMPLETED,
            now,
        )

    def use_feature(
        self,
        user_id: str,
        feature: str,
        now: datetime,
    ) -> bool:
        user = self._get_user(user_id)

        if not feature or not feature.strip():
            raise ValidationError("Feature name cannot be empty.")

        self.expire_trial_if_needed(user, now)

        limit = self.FEATURE_LIMITS[user.plan]

        if len(user.features_used) >= limit and feature not in user.features_used:
            raise BusinessRuleError(
                f"Feature limit reached for {user.plan.value} plan."
            )

        user.features_used.add(feature)
        user.monthly_usage += 1
        user.last_active = now

        self.record_event(
            user_id,
            EventType.FEATURE_USED,
            now,
            {"feature": feature},
        )

        if self.ACTIVATION_FEATURES.issubset(user.features_used):
            if user.activated_at is None:
                user.activated_at = now

                self.record_event(
                    user_id,
                    EventType.ACTIVATION,
                    now,
                    {"activation_type": "core_value_milestone"},
                )

        return user.activated_at is not None

    def send_invitation(
        self,
        user_id: str,
        now: datetime,
    ) -> None:
        user = self._get_user(user_id)

        if user.plan == PlanType.FREE and user.invitations_sent >= 5:
            raise BusinessRuleError("Free invitation limit reached.")

        user.invitations_sent += 1

        self.record_event(
            user_id,
            EventType.INVITATION_SENT,
            now,
            {"invitation_number": user.invitations_sent},
        )

    def upgrade(
        self,
        user_id: str,
        target_plan: PlanType,
        now: datetime,
    ) -> None:
        user = self._get_user(user_id)

        if target_plan not in (PlanType.PAID, PlanType.ENTERPRISE):
            raise ValidationError("Upgrade target must be a paid plan.")

        if user.subscription_status == SubscriptionStatus.ACTIVE:
            raise BusinessRuleError("User already has an active subscription.")

        if user.activated_at is None:
            raise BusinessRuleError(
                "Activation milestone must be achieved before self-service upgrade."
            )

        previous_plan = user.plan
        user.plan = target_plan
        user.subscription_status = SubscriptionStatus.ACTIVE
        user.trial_end = None

        self.monthly_revenue += self.PRICES[target_plan]

        self.record_event(
            user_id,
            EventType.UPGRADE,
            now,
            {
                "previous_plan": previous_plan.value,
                "new_plan": target_plan.value,
                "monthly_price": self.PRICES[target_plan],
            },
        )

    def downgrade(self, user_id: str, now: datetime) -> None:
        user = self._get_user(user_id)

        if user.subscription_status != SubscriptionStatus.ACTIVE:
            raise BusinessRuleError("No active subscription to downgrade.")

        previous_plan = user.plan

        self.monthly_revenue -= self.PRICES[previous_plan]
        self.monthly_revenue = max(0.0, self.monthly_revenue)

        user.plan = PlanType.FREE
        user.subscription_status = SubscriptionStatus.CANCELLED
        user.trial_end = None

        self.record_event(
            user_id,
            EventType.DOWNGRADE,
            now,
            {"previous_plan": previous_plan.value},
        )

        self.record_event(user_id, EventType.CANCELLATION, now)

    def expand_account(
        self,
        user_id: str,
        now: datetime,
    ) -> bool:
        user = self._get_user(user_id)

        if user.plan != PlanType.PAID:
            return False

        # Expansion is based on sustained usage, not one isolated event.
        if user.monthly_usage < 50:
            return False

        self.monthly_revenue -= self.PRICES[PlanType.PAID]
        self.monthly_revenue += self.PRICES[PlanType.ENTERPRISE]

        user.plan = PlanType.ENTERPRISE

        self.record_event(
            user_id,
            EventType.UPGRADE,
            now,
            {
                "expansion": True,
                "reason": "usage_threshold",
                "monthly_price": self.PRICES[PlanType.ENTERPRISE],
            },
        )

        return True

    def expire_trial_if_needed(
        self,
        user: User,
        now: datetime,
    ) -> bool:
        if (
            user.subscription_status == SubscriptionStatus.TRIALING
            and user.trial_end is not None
            and now >= user.trial_end
        ):
            user.plan = PlanType.FREE
            user.subscription_status = SubscriptionStatus.EXPIRED

            self.record_event(
                user.user_id,
                EventType.DOWNGRADE,
                now,
                {"reason": "trial_expired"},
            )

            return True

        return False

    def process_trial_expirations(self, now: datetime) -> int:
        expired = 0

        for user in self.users.values():
            if self.expire_trial_if_needed(user, now):
                expired += 1

        return expired

    def calculate_metrics(self) -> GrowthMetrics:
        total = len(self.users)

        activated = sum(
            user.activated_at is not None
            for user in self.users.values()
        )

        paying = sum(
            user.subscription_status == SubscriptionStatus.ACTIVE
            for user in self.users.values()
        )

        trials = sum(
            any(
                event.user_id == user.user_id
                and event.properties.get("acquisition_model") == "free_trial"
                for event in self.events
            )
            for user in self.users.values()
        )

        trial_conversions = sum(
            any(
                event.user_id == user.user_id
                and event.event_type == EventType.UPGRADE
                for event in self.events
            )
            for user in self.users.values()
            if any(
                event.user_id == user.user_id
                and event.properties.get("acquisition_model") == "free_trial"
                for event in self.events
            )
        )

        cancellations = sum(
            event.event_type == EventType.CANCELLATION
            for event in self.events
        )

        referrals = sum(
            event.event_type == EventType.REFERRAL
            for event in self.events
        )

        return GrowthMetrics(
            signups=total,
            activated_users=activated,
            paying_users=paying,
            trial_users=trials,
            conversion_rate=round(paying / total * 100, 2) if total else 0.0,
            activation_rate=round(activated / total * 100, 2) if total else 0.0,
            trial_conversion_rate=(
                round(trial_conversions / trials * 100, 2)
                if trials else 0.0
            ),
            average_revenue_per_user=(
                round(self.monthly_revenue / paying, 2)
                if paying else 0.0
            ),
            monthly_recurring_revenue=round(self.monthly_revenue, 2),
            churn_rate=round(cancellations / total * 100, 2) if total else 0.0,
            referral_rate=round(referrals / total * 100, 2) if total else 0.0,
        )

    def retention_cohorts(self) -> dict[str, dict[str, int]]:
        cohorts: dict[str, dict[str, int]] = defaultdict(
            lambda: {"signups": 0, "activated": 0, "paid": 0}
        )

        for user in self.users.values():
            month = user.created_at.strftime("%Y-%m")
            cohorts[month]["signups"] += 1
            cohorts[month]["activated"] += int(user.activated_at is not None)
            cohorts[month]["paid"] += int(
                user.subscription_status == SubscriptionStatus.ACTIVE
            )

        return dict(cohorts)

    def funnel_report(self) -> dict[str, int]:
        counts = Counter(event.event_type for event in self.events)

        return {
            "signups": counts[EventType.SIGNUP],
            "onboarding_completed": counts[EventType.ONBOARDING_COMPLETED],
            "activated": counts[EventType.ACTIVATION],
            "upgrades": counts[EventType.UPGRADE],
            "cancellations": counts[EventType.CANCELLATION],
            "referrals": counts[EventType.REFERRAL],
        }

    def save_report(self, filename: str = "growth_report.json") -> None:
        metrics = asdict(self.calculate_metrics())

        report = {
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "metrics": metrics,
            "funnel": self.funnel_report(),
            "cohorts": self.retention_cohorts(),
            "users": len(self.users),
            "events": len(self.events),
        }

        destination = Path(filename)

        # Avoid writing outside the selected working directory.
        if destination.is_absolute() or ".." in destination.parts:
            raise ValidationError("Report path must be relative and safe.")

        temporary = destination.with_suffix(destination.suffix + ".tmp")

        try:
            temporary.write_text(
                json.dumps(report, indent=2),
                encoding="utf-8",
            )
            temporary.replace(destination)
        except OSError:
            temporary.unlink(missing_ok=True)
            logger.exception("Unable to save growth report.")
            raise

    def _get_user(self, user_id: str) -> User:
        try:
            return self.users[user_id]
        except KeyError as exc:
            raise ValidationError("Unknown user identifier.") from exc


def run_demo() -> None:
    engine = ProductGrowthEngine(trial_days=14)

    now = datetime(2026, 12, 7, 10, 0, tzinfo=timezone.utc)

    alice = engine.signup(
        "alice@example.com",
        now,
        start_trial=True,
    )

    bob = engine.signup(
        "bob@example.com",
        now,
        start_trial=False,
        referred_by=alice.user_id,
    )

    engine.complete_onboarding(alice.user_id, now)
    engine.complete_onboarding(bob.user_id, now)

    for feature in engine.ACTIVATION_FEATURES:
        engine.use_feature(alice.user_id, feature, now)

    engine.upgrade(alice.user_id, PlanType.PAID, now)
    engine.send_invitation(alice.user_id, now)

    for feature in engine.ACTIVATION_FEATURES:
        engine.use_feature(bob.user_id, feature, now)

    print("\nPRODUCT-LED GROWTH REPORT")
    print("=" * 45)

    for key, value in asdict(engine.calculate_metrics()).items():
        print(f"{key:30} {value}")

    print("\nFUNNEL")
    for stage, count in engine.funnel_report().items():
        print(f"{stage:30} {count}")

    print("\nCOHORTS")
    print(json.dumps(engine.retention_cohorts(), indent=2))

    assert len(engine.users) == 2
    assert alice.activated_at is not None
    assert alice.plan == PlanType.PAID
    assert engine.monthly_revenue == 49.0

    try:
        engine.upgrade(alice.user_id, PlanType.ENTERPRISE, now)
    except BusinessRuleError as exc:
        print(f"\nExpected business-rule rejection: {exc}")

    try:
        engine.signup("invalid-email", now)
    except ValidationError as exc:
        print(f"Expected validation rejection: {exc}")

    print("\nAll demonstration assertions passed.")


if __name__ == "__main__":
    run_demo()
