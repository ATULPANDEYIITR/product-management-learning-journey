#!/usr/bin/env python3
"""
Platform Products: Platforms, Ecosystems, APIs, Developers, and Network Effects.

A self-contained platform ecosystem simulator covering:
- Platform ownership and governance
- Developers, applications, and API subscriptions
- API usage, quotas, rate limiting, and billing
- Provider-consumer network effects
- Ecosystem health and platform growth
- Developer onboarding and application lifecycle
- Trust, security, and operational policies
- JSON persistence and automated tests

Requires Python 3.10 or later.
Uses only the Python standard library.
"""

from __future__ import annotations

import json
import logging
import math
import re
import tempfile
import unittest

from collections import defaultdict
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from threading import RLock
from typing import Any
from uuid import uuid4


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
)
logger = logging.getLogger("platform_ecosystem")


# ============================================================
# DOMAIN TYPES
# ============================================================

class PlatformStatus(str, Enum):
    ACTIVE = "active"
    MAINTENANCE = "maintenance"
    SUSPENDED = "suspended"


class DeveloperStatus(str, Enum):
    PENDING = "pending"
    VERIFIED = "verified"
    SUSPENDED = "suspended"


class ApplicationStatus(str, Enum):
    DRAFT = "draft"
    UNDER_REVIEW = "under_review"
    APPROVED = "approved"
    REJECTED = "rejected"
    SUSPENDED = "suspended"


class SubscriptionStatus(str, Enum):
    ACTIVE = "active"
    EXPIRED = "expired"
    CANCELLED = "cancelled"


class NetworkRole(str, Enum):
    PROVIDER = "provider"
    CONSUMER = "consumer"
    BOTH = "both"


class PlatformError(Exception):
    """Base domain exception."""


class ValidationError(PlatformError):
    pass


class AuthorizationError(PlatformError):
    pass


class QuotaExceededError(PlatformError):
    pass


class StateTransitionError(PlatformError):
    pass


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def validate_identifier(value: str, field_name: str) -> str:
    if not isinstance(value, str) or not re.fullmatch(
        r"[A-Za-z0-9][A-Za-z0-9_.-]{2,63}", value
    ):
        raise ValidationError(f"Invalid {field_name}: {value!r}")
    return value


def validate_nonnegative(value: int, field_name: str) -> None:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise ValidationError(f"{field_name} must be a nonnegative integer")


# ============================================================
# PLATFORM AND ECOSYSTEM
# ============================================================

@dataclass
class Platform:
    platform_id: str
    name: str
    description: str
    status: PlatformStatus = PlatformStatus.ACTIVE
    api_version: str = "v1"
    monthly_api_limit: int = 1_000_000
    active_api_calls: int = 0
    total_api_calls: int = 0
    created_at: datetime = field(default_factory=utc_now)

    def __post_init__(self) -> None:
        validate_identifier(self.platform_id, "platform ID")
        if not self.name.strip():
            raise ValidationError("Platform name cannot be empty")
        validate_nonnegative(self.monthly_api_limit, "monthly API limit")

    def record_api_call(self) -> None:
        if self.status != PlatformStatus.ACTIVE:
            raise StateTransitionError("Platform is not accepting API requests")

        if self.active_api_calls >= self.monthly_api_limit:
            raise QuotaExceededError("Platform-wide API quota exceeded")

        self.active_api_calls += 1
        self.total_api_calls += 1


@dataclass
class Developer:
    developer_id: str
    organization: str
    email: str
    status: DeveloperStatus = DeveloperStatus.PENDING
    applications: set[str] = field(default_factory=set)
    joined_at: datetime = field(default_factory=utc_now)

    def __post_init__(self) -> None:
        validate_identifier(self.developer_id, "developer ID")
        if not self.organization.strip():
            raise ValidationError("Organization is required")
        if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", self.email):
            raise ValidationError("Invalid developer email")


@dataclass
class Application:
    application_id: str
    developer_id: str
    platform_id: str
    name: str
    requested_scopes: set[str]
    status: ApplicationStatus = ApplicationStatus.DRAFT
    approved_scopes: set[str] = field(default_factory=set)
    api_calls: int = 0
    created_at: datetime = field(default_factory=utc_now)

    def __post_init__(self) -> None:
        validate_identifier(self.application_id, "application ID")
        if not self.name.strip():
            raise ValidationError("Application name is required")
        if not self.requested_scopes:
            raise ValidationError("At least one API scope is required")


@dataclass
class Subscription:
    subscription_id: str
    application_id: str
    tier: str
    monthly_quota: int
    price_per_thousand: float
    status: SubscriptionStatus = SubscriptionStatus.ACTIVE
    usage: int = 0

    def __post_init__(self) -> None:
        validate_identifier(self.subscription_id, "subscription ID")
        validate_nonnegative(self.monthly_quota, "monthly quota")
        if self.price_per_thousand < 0 or not math.isfinite(
            self.price_per_thousand
        ):
            raise ValidationError("Invalid subscription price")

    def consume(self, amount: int = 1) -> None:
        validate_nonnegative(amount, "usage amount")

        if self.status != SubscriptionStatus.ACTIVE:
            raise StateTransitionError("Subscription is not active")

        if self.usage + amount > self.monthly_quota:
            raise QuotaExceededError(
                f"Quota exceeded for subscription {self.subscription_id}"
            )

        self.usage += amount

    @property
    def estimated_cost(self) -> float:
        return self.usage * self.price_per_thousand / 1000


@dataclass
class NetworkParticipant:
    participant_id: str
    role: NetworkRole
    quality_score: float = 1.0

    def __post_init__(self) -> None:
        if not 0 <= self.quality_score <= 1:
            raise ValidationError("Quality score must be between 0 and 1")


# ============================================================
# NETWORK EFFECTS
# ============================================================

class NetworkEffects:
    """
    Models direct and cross-side network effects.

    Direct effects:
        Value grows with participants on the same side.

    Cross-side effects:
        Providers benefit from consumers and consumers benefit
        from available providers.

    Metcalfe-style value is calculated separately as n(n-1)/2.
    """

    def __init__(
        self,
        provider_weight: float = 0.6,
        consumer_weight: float = 0.4,
    ):
        if provider_weight < 0 or consumer_weight < 0:
            raise ValidationError("Network weights cannot be negative")

        if provider_weight + consumer_weight == 0:
            raise ValidationError("At least one network weight is required")

        total = provider_weight + consumer_weight
        self.provider_weight = provider_weight / total
        self.consumer_weight = consumer_weight / total

    @staticmethod
    def metcalfe_value(participants: int) -> int:
        validate_nonnegative(participants, "participant count")
        return participants * (participants - 1) // 2

    def evaluate(
        self,
        providers: list[NetworkParticipant],
        consumers: list[NetworkParticipant],
    ) -> dict[str, float]:
        provider_count = len(providers)
        consumer_count = len(consumers)

        provider_quality = (
            sum(p.quality_score for p in providers) / provider_count
            if provider_count else 0.0
        )

        consumer_quality = (
            sum(c.quality_score for c in consumers) / consumer_count
            if consumer_count else 0.0
        )

        # A cross-side product is zero if either side is absent.
        cross_side_value = provider_count * consumer_count

        direct_value = (
            self.provider_weight * self.metcalfe_value(provider_count)
            + self.consumer_weight * self.metcalfe_value(consumer_count)
        )

        quality_factor = (
            (provider_quality + consumer_quality) / 2
            if provider_count and consumer_count else 0.0
        )

        return {
            "providers": float(provider_count),
            "consumers": float(consumer_count),
            "direct_network_value": float(direct_value),
            "cross_side_value": float(cross_side_value),
            "quality_factor": quality_factor,
            "quality_adjusted_cross_side_value": (
                cross_side_value * quality_factor
            ),
            "metcalfe_total": float(
                self.metcalfe_value(provider_count + consumer_count)
            ),
        }


# ============================================================
# PLATFORM ECOSYSTEM SERVICE
# ============================================================

class PlatformEcosystem:
    ALLOWED_SCOPES = {
        "catalog:read",
        "catalog:write",
        "orders:read",
        "orders:write",
        "analytics:read",
        "identity:read",
    }

    def __init__(self):
        self.platforms: dict[str, Platform] = {}
        self.developers: dict[str, Developer] = {}
        self.applications: dict[str, Application] = {}
        self.subscriptions: dict[str, Subscription] = {}
        self.participants: dict[str, NetworkParticipant] = {}
        self.audit_log: list[dict[str, Any]] = []
        self._lock = RLock()

    def _audit(self, event: str, entity_id: str, details: str) -> None:
        self.audit_log.append({
            "event_id": str(uuid4()),
            "event": event,
            "entity_id": entity_id,
            "details": details,
            "timestamp": utc_now().isoformat(),
        })

    def register_platform(self, platform: Platform) -> None:
        with self._lock:
            if platform.platform_id in self.platforms:
                raise ValidationError("Platform already exists")

            self.platforms[platform.platform_id] = platform
            self._audit("PLATFORM_REGISTERED", platform.platform_id, platform.name)

    def register_developer(self, developer: Developer) -> None:
        with self._lock:
            if developer.developer_id in self.developers:
                raise ValidationError("Developer already exists")

            if any(
                item.email.casefold() == developer.email.casefold()
                for item in self.developers.values()
            ):
                raise ValidationError("Developer email already registered")

            self.developers[developer.developer_id] = developer
            self._audit(
                "DEVELOPER_REGISTERED",
                developer.developer_id,
                developer.organization,
            )

    def verify_developer(self, developer_id: str) -> None:
        with self._lock:
            developer = self._get_developer(developer_id)

            if developer.status == DeveloperStatus.SUSPENDED:
                raise StateTransitionError("Suspended developer cannot be verified")

            developer.status = DeveloperStatus.VERIFIED
            self._audit("DEVELOPER_VERIFIED", developer_id, "Identity verified")

    def _get_developer(self, developer_id: str) -> Developer:
        try:
            return self.developers[developer_id]
        except KeyError as exc:
            raise ValidationError("Unknown developer") from exc

    def _get_application(self, application_id: str) -> Application:
        try:
            return self.applications[application_id]
        except KeyError as exc:
            raise ValidationError("Unknown application") from exc

    def submit_application(self, application: Application) -> None:
        with self._lock:
            developer = self._get_developer(application.developer_id)

            if application.application_id in self.applications:
                raise ValidationError("Application already exists")

            if application.platform_id not in self.platforms:
                raise ValidationError("Unknown platform")

            if developer.status != DeveloperStatus.VERIFIED:
                raise AuthorizationError("Developer verification is required")

            unknown_scopes = application.requested_scopes - self.ALLOWED_SCOPES
            if unknown_scopes:
                raise ValidationError(
                    f"Unsupported scopes: {sorted(unknown_scopes)}"
                )

            application.status = ApplicationStatus.UNDER_REVIEW
            self.applications[application.application_id] = application
            developer.applications.add(application.application_id)

            self._audit(
                "APPLICATION_SUBMITTED",
                application.application_id,
                ",".join(sorted(application.requested_scopes)),
            )

    def review_application(
        self,
        application_id: str,
        approved: bool,
        approved_scopes: set[str] | None = None,
    ) -> None:
        with self._lock:
            application = self._get_application(application_id)

            if application.status != ApplicationStatus.UNDER_REVIEW:
                raise StateTransitionError("Application is not under review")

            if not approved:
                application.status = ApplicationStatus.REJECTED
                self._audit("APPLICATION_REJECTED", application_id, "Rejected")
                return

            scopes = (
                set(application.requested_scopes)
                if approved_scopes is None
                else set(approved_scopes)
            )

            if not scopes or not scopes.issubset(application.requested_scopes):
                raise ValidationError(
                    "Approved scopes must be a nonempty subset of requested scopes"
                )

            application.approved_scopes = scopes
            application.status = ApplicationStatus.APPROVED

            self._audit(
                "APPLICATION_APPROVED",
                application_id,
                ",".join(sorted(scopes)),
            )

    def create_subscription(
        self,
        subscription: Subscription,
    ) -> None:
        with self._lock:
            application = self._get_application(subscription.application_id)

            if application.status != ApplicationStatus.APPROVED:
                raise AuthorizationError("Application must be approved")

            if subscription.subscription_id in self.subscriptions:
                raise ValidationError("Subscription already exists")

            self.subscriptions[subscription.subscription_id] = subscription

            self._audit(
                "SUBSCRIPTION_CREATED",
                subscription.subscription_id,
                subscription.tier,
            )

    def record_api_usage(
        self,
        application_id: str,
        subscription_id: str,
        scope: str,
        amount: int = 1,
    ) -> dict[str, Any]:
        validate_nonnegative(amount, "usage amount")

        if amount == 0:
            raise ValidationError("Usage amount must be positive")

        with self._lock:
            application = self._get_application(application_id)

            if application.status != ApplicationStatus.APPROVED:
                raise AuthorizationError("Application is not approved")

            if scope not in application.approved_scopes:
                raise AuthorizationError("Requested scope is not authorized")

            try:
                subscription = self.subscriptions[subscription_id]
            except KeyError as exc:
                raise ValidationError("Unknown subscription") from exc

            if subscription.application_id != application_id:
                raise AuthorizationError(
                    "Subscription does not belong to this application"
                )

            platform = self.platforms[application.platform_id]

            # Validate every quota before changing any usage counter.
            if subscription.status != SubscriptionStatus.ACTIVE:
                raise StateTransitionError("Subscription is inactive")

            if subscription.usage + amount > subscription.monthly_quota:
                raise QuotaExceededError("Application quota exceeded")

            if platform.status != PlatformStatus.ACTIVE:
                raise StateTransitionError("Platform is unavailable")

            if platform.active_api_calls + amount > platform.monthly_api_limit:
                raise QuotaExceededError("Platform-wide quota exceeded")

            # Changes occur together while holding the ecosystem lock.
            subscription.consume(amount)
            platform.active_api_calls += amount
            platform.total_api_calls += amount
            application.api_calls += amount

            self._audit(
                "API_USAGE",
                application_id,
                f"scope={scope}; amount={amount}",
            )

            return {
                "application_id": application_id,
                "subscription_id": subscription_id,
                "amount": amount,
                "subscription_usage": subscription.usage,
                "estimated_cost": round(subscription.estimated_cost, 4),
            }

    def suspend_application(self, application_id: str, reason: str) -> None:
        with self._lock:
            application = self._get_application(application_id)

            if application.status not in {
                ApplicationStatus.APPROVED,
                ApplicationStatus.UNDER_REVIEW,
            }:
                raise StateTransitionError("Application cannot be suspended")

            application.status = ApplicationStatus.SUSPENDED

            for subscription in self.subscriptions.values():
                if subscription.application_id == application_id:
                    subscription.status = SubscriptionStatus.CANCELLED

            self._audit("APPLICATION_SUSPENDED", application_id, reason)

    def register_participant(
        self,
        participant: NetworkParticipant,
    ) -> None:
        with self._lock:
            if participant.participant_id in self.participants:
                raise ValidationError("Participant already exists")

            self.participants[participant.participant_id] = participant

    def network_metrics(self) -> dict[str, float]:
        with self._lock:
            providers = [
                p for p in self.participants.values()
                if p.role in {NetworkRole.PROVIDER, NetworkRole.BOTH}
            ]

            consumers = [
                p for p in self.participants.values()
                if p.role in {NetworkRole.CONSUMER, NetworkRole.BOTH}
            ]

            return NetworkEffects().evaluate(providers, consumers)

    def platform_report(self) -> dict[str, Any]:
        with self._lock:
            approved = sum(
                a.status == ApplicationStatus.APPROVED
                for a in self.applications.values()
            )

            return {
                "platforms": len(self.platforms),
                "developers": len(self.developers),
                "applications": len(self.applications),
                "approved_applications": approved,
                "subscriptions": len(self.subscriptions),
                "total_api_calls": sum(
                    p.total_api_calls for p in self.platforms.values()
                ),
                "subscription_revenue": round(
                    sum(s.estimated_cost for s in self.subscriptions.values()),
                    2,
                ),
                "network": self.network_metrics(),
            }

    def save(self, destination: Path) -> None:
        """
        Write an atomic JSON snapshot.

        The snapshot is an operational export, not a replacement
        for a transactional production database.
        """
        with self._lock:
            data = {
                "platforms": [
                    {
                        **asdict(p),
                        "status": p.status.value,
                        "created_at": p.created_at.isoformat(),
                    }
                    for p in self.platforms.values()
                ],
                "developers": [
                    {
                        **asdict(d),
                        "status": d.status.value,
                        "applications": sorted(d.applications),
                        "joined_at": d.joined_at.isoformat(),
                    }
                    for d in self.developers.values()
                ],
                "applications": [
                    {
                        **asdict(a),
                        "status": a.status.value,
                        "requested_scopes": sorted(a.requested_scopes),
                        "approved_scopes": sorted(a.approved_scopes),
                        "created_at": a.created_at.isoformat(),
                    }
                    for a in self.applications.values()
                ],
                "subscriptions": [
                    {
                        **asdict(s),
                        "status": s.status.value,
                    }
                    for s in self.subscriptions.values()
                ],
                "participants": [
                    {
                        **asdict(p),
                        "role": p.role.value,
                    }
                    for p in self.participants.values()
                ],
                "audit_log": self.audit_log,
            }

            destination.parent.mkdir(parents=True, exist_ok=True)

            temporary = destination.with_suffix(destination.suffix + ".tmp")

            try:
                temporary.write_text(
                    json.dumps(data, indent=2),
                    encoding="utf-8",
                )
                temporary.replace(destination)
            except OSError:
                temporary.unlink(missing_ok=True)
                raise


# ============================================================
# TESTS
# ============================================================

class PlatformTests(unittest.TestCase):

    def setUp(self):
        self.ecosystem = PlatformEcosystem()

        self.ecosystem.register_platform(
            Platform(
                "marketplace01",
                "Enterprise Marketplace",
                "B2B API and application marketplace",
                monthly_api_limit=1000,
            )
        )

        self.ecosystem.register_developer(
            Developer(
                "developer01",
                "Acme Technologies",
                "engineering@acme.example",
            )
        )

        self.ecosystem.verify_developer("developer01")

        self.ecosystem.submit_application(
            Application(
                "application01",
                "developer01",
                "marketplace01",
                "Inventory Integration",
                {"catalog:read", "orders:read"},
            )
        )

        self.ecosystem.review_application(
            "application01",
            True,
            {"catalog:read"},
        )

        self.ecosystem.create_subscription(
            Subscription(
                "subscription01",
                "application01",
                "standard",
                100,
                2.5,
            )
        )

    def test_api_usage(self):
        result = self.ecosystem.record_api_usage(
            "application01",
            "subscription01",
            "catalog:read",
            10,
        )
        self.assertEqual(result["subscription_usage"], 10)

    def test_unauthorized_scope(self):
        with self.assertRaises(AuthorizationError):
            self.ecosystem.record_api_usage(
                "application01",
                "subscription01",
                "orders:read",
            )

    def test_quota_exceeded(self):
        with self.assertRaises(QuotaExceededError):
            self.ecosystem.record_api_usage(
                "application01",
                "subscription01",
                "catalog:read",
                101,
            )

    def test_atomic_failure(self):
        platform = self.ecosystem.platforms["marketplace01"]

        with self.assertRaises(QuotaExceededError):
            self.ecosystem.record_api_usage(
                "application01",
                "subscription01",
                "catalog:read",
                101,
            )

        self.assertEqual(platform.total_api_calls, 0)
        self.assertEqual(
            self.ecosystem.subscriptions["subscription01"].usage,
            0,
        )

    def test_network_effects(self):
        self.ecosystem.register_participant(
            NetworkParticipant("provider01", NetworkRole.PROVIDER)
        )
        self.ecosystem.register_participant(
            NetworkParticipant("consumer01", NetworkRole.CONSUMER)
        )

        metrics = self.ecosystem.network_metrics()
        self.assertEqual(metrics["cross_side_value"], 1)

    def test_metcalfe_value(self):
        self.assertEqual(NetworkEffects.metcalfe_value(5), 10)

    def test_invalid_email(self):
        with self.assertRaises(ValidationError):
            Developer("developer02", "Acme", "invalid-email")

    def test_duplicate_email(self):
        with self.assertRaises(ValidationError):
            self.ecosystem.register_developer(
                Developer(
                    "developer02",
                    "Another Organization",
                    "ENGINEERING@ACME.EXAMPLE",
                )
            )

    def test_suspend_application(self):
        self.ecosystem.suspend_application(
            "application01",
            "Security policy violation",
        )

        with self.assertRaises(AuthorizationError):
            self.ecosystem.record_api_usage(
                "application01",
                "subscription01",
                "catalog:read",
            )


# ============================================================
# DEMONSTRATION
# ============================================================

def demonstration() -> None:
    ecosystem = PlatformEcosystem()

    ecosystem.register_platform(
        Platform(
            platform_id="cloudmarket01",
            name="Cloud Integration Marketplace",
            description="Enterprise API ecosystem",
            monthly_api_limit=500_000,
        )
    )

    ecosystem.register_developer(
        Developer(
            "dev_acme",
            "Acme Technologies",
            "platform@acme.example",
        )
    )

    ecosystem.verify_developer("dev_acme")

    ecosystem.submit_application(
        Application(
            "app_inventory",
            "dev_acme",
            "cloudmarket01",
            "Inventory Intelligence",
            {
                "catalog:read",
                "orders:read",
                "analytics:read",
            },
        )
    )

    ecosystem.review_application(
        "app_inventory",
        True,
        {"catalog:read", "analytics:read"},
    )

    ecosystem.create_subscription(
        Subscription(
            "sub_enterprise",
            "app_inventory",
            "enterprise",
            monthly_quota=100_000,
            price_per_thousand=1.25,
        )
    )

    usage = ecosystem.record_api_usage(
        "app_inventory",
        "sub_enterprise",
        "catalog:read",
        25_000,
    )

    ecosystem.register_participant(
        NetworkParticipant("supplier_a", NetworkRole.PROVIDER, 0.95)
    )
    ecosystem.register_participant(
        NetworkParticipant("supplier_b", NetworkRole.PROVIDER, 0.90)
    )
    ecosystem.register_participant(
        NetworkParticipant("buyer_a", NetworkRole.CONSUMER, 0.95)
    )
    ecosystem.register_participant(
        NetworkParticipant("buyer_b", NetworkRole.CONSUMER, 0.85)
    )

    print("\nPLATFORM ECOSYSTEM REPORT")
    print(json.dumps(ecosystem.platform_report(), indent=2))

    print("\nAPI USAGE")
    print(json.dumps(usage, indent=2))

    print("\nAUDIT EVENTS:", len(ecosystem.audit_log))

    with tempfile.TemporaryDirectory() as directory:
        snapshot = Path(directory) / "ecosystem.json"
        ecosystem.save(snapshot)
        print("Snapshot written:", snapshot.stat().st_size, "bytes")


if __name__ == "__main__":
    demonstration()
    print("\nAUTOMATED TESTS")
    unittest.main(argv=["platform_ecosystem"], exit=False)
