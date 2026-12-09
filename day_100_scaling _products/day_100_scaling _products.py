
#!/usr/bin/env python3
"""Product Scaling Simulator.

Models infrastructure capacity, demand forecasting, autoscaling, regional
deployment, localization, organizational ownership, and reliability controls.
Uses only the Python standard library.
"""

from __future__ import annotations

import argparse
import json
import logging
import math
import sys
import unittest
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from typing import Any


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
)
logger = logging.getLogger("product_scaling")


class ScalingError(Exception):
    """Base exception for scaling operations."""


class ValidationError(ScalingError):
    """Invalid product or infrastructure configuration."""


class CapacityError(ScalingError):
    """Demand cannot be served within available capacity."""


class RegionStatus(str, Enum):
    ACTIVE = "active"
    DEGRADED = "degraded"
    OFFLINE = "offline"


class DeploymentStatus(str, Enum):
    PLANNED = "planned"
    DEPLOYED = "deployed"
    ROLLED_BACK = "rolled_back"


@dataclass(frozen=True)
class Region:
    name: str
    country: str
    currency: str
    language: str
    timezone_name: str
    status: RegionStatus = RegionStatus.ACTIVE
    data_residency: bool = False

    def __post_init__(self) -> None:
        for value in (
            self.name,
            self.country,
            self.currency,
            self.language,
            self.timezone_name,
        ):
            if not value.strip():
                raise ValidationError("Region fields cannot be empty.")


@dataclass
class Service:
    name: str
    replicas: int
    min_replicas: int
    max_replicas: int
    requests_per_replica: float
    cpu_limit: float = 100.0
    target_utilization: float = 70.0

    def __post_init__(self) -> None:
        if not self.name.strip():
            raise ValidationError("Service name is required.")
        if not 1 <= self.min_replicas <= self.replicas <= self.max_replicas:
            raise ValidationError("Invalid replica boundaries.")
        if self.requests_per_replica <= 0:
            raise ValidationError("Replica capacity must be positive.")
        if not 1 <= self.target_utilization <= 100:
            raise ValidationError("Invalid target utilization.")


@dataclass
class Product:
    product_id: str
    name: str
    services: dict[str, Service]
    regions: dict[str, Region]
    monthly_budget: float
    monthly_spend: float = 0.0
    request_history: list[int] = field(default_factory=list)

    def __post_init__(self) -> None:
        if not self.product_id or not self.name.strip():
            raise ValidationError("Product identity is required.")
        if self.monthly_budget <= 0:
            raise ValidationError("Monthly budget must be positive.")
        if not self.services or not self.regions:
            raise ValidationError("At least one service and region are required.")


@dataclass
class ScalingDecision:
    service: str
    previous_replicas: int
    desired_replicas: int
    demand: int
    capacity: float
    utilization: float
    reason: str


@dataclass
class ReliabilityMetrics:
    total_requests: int = 0
    successful_requests: int = 0
    failed_requests: int = 0
    latency_samples: list[float] = field(default_factory=list)

    @property
    def availability(self) -> float:
        if self.total_requests == 0:
            return 100.0
        return self.successful_requests / self.total_requests * 100

    @property
    def p95_latency(self) -> float:
        if not self.latency_samples:
            return 0.0
        values = sorted(self.latency_samples)
        index = math.ceil(0.95 * len(values)) - 1
        return values[index]


class DemandForecaster:
    """Weighted moving average with bounded growth projection."""

    @staticmethod
    def forecast(history: list[int], growth_factor: float = 1.0) -> int:
        if not 0.1 <= growth_factor <= 10:
            raise ValidationError("Growth factor must be between 0.1 and 10.")

        if not history:
            return 0

        if any(value < 0 for value in history):
            raise ValidationError("Demand cannot be negative.")

        recent = history[-5:]
        weights = list(range(1, len(recent) + 1))
        average = sum(
            value * weight
            for value, weight in zip(recent, weights)
        ) / sum(weights)

        return math.ceil(average * growth_factor)


class Autoscaler:
    """Calculates desired replicas while enforcing capacity boundaries."""

    @staticmethod
    def evaluate(service: Service, demand: int) -> ScalingDecision:
        if demand < 0:
            raise ValidationError("Demand cannot be negative.")

        previous = service.replicas
        target_capacity = (
            service.requests_per_replica
            * service.target_utilization / 100
        )

        desired = max(
            service.min_replicas,
            math.ceil(demand / target_capacity),
        )
        desired = min(desired, service.max_replicas)

        capacity = desired * service.requests_per_replica
        utilization = demand / capacity * 100 if capacity else 0.0

        if demand > capacity:
            reason = "Maximum capacity reached; demand exceeds provisioned capacity."
        elif desired > previous:
            reason = "Scale out."
        elif desired < previous:
            reason = "Scale in."
        else:
            reason = "Capacity unchanged."

        service.replicas = desired

        return ScalingDecision(
            service=service.name,
            previous_replicas=previous,
            desired_replicas=desired,
            demand=demand,
            capacity=capacity,
            utilization=round(utilization, 2),
            reason=reason,
        )


class CostEstimator:
    """Estimates monthly infrastructure spending."""

    @staticmethod
    def estimate(
        services: dict[str, Service],
        hourly_replica_cost: float = 0.08,
        hours_per_month: int = 730,
    ) -> float:
        if hourly_replica_cost < 0 or hours_per_month <= 0:
            raise ValidationError("Invalid cost parameters.")

        replicas = sum(service.replicas for service in services.values())
        return replicas * hourly_replica_cost * hours_per_month


class LocalizationService:
    """Maintains explicit regional formatting configuration."""

    def __init__(self, regions: dict[str, Region]):
        self.regions = regions

    def get_configuration(self, region_name: str) -> dict[str, str]:
        region = self.regions.get(region_name)
        if region is None:
            raise ValidationError(f"Unknown region: {region_name}")

        return {
            "region": region.name,
            "country": region.country,
            "language": region.language,
            "currency": region.currency,
            "timezone": region.timezone_name,
        }


class DeploymentManager:
    """Validates deployments and supports rollback."""

    def __init__(self):
        self.deployments: dict[str, DeploymentStatus] = {}

    def deploy(
        self,
        service_name: str,
        target_region: Region,
        health_check_passed: bool,
    ) -> DeploymentStatus:
        if not service_name.strip():
            raise ValidationError("Service name is required.")

        if target_region.status == RegionStatus.OFFLINE:
            raise ScalingError("Cannot deploy into an offline region.")

        if not health_check_passed:
            self.deployments[service_name] = DeploymentStatus.ROLLED_BACK
            return DeploymentStatus.ROLLED_BACK

        self.deployments[service_name] = DeploymentStatus.DEPLOYED
        return DeploymentStatus.DEPLOYED

    def rollback(self, service_name: str) -> None:
        if service_name not in self.deployments:
            raise ValidationError("Deployment does not exist.")

        self.deployments[service_name] = DeploymentStatus.ROLLED_BACK


class ReliabilityMonitor:
    """Tracks availability, errors, and latency."""

    def __init__(
        self,
        availability_target: float = 99.9,
        latency_target_ms: float = 500,
    ):
        if not 0 < availability_target <= 100:
            raise ValidationError("Invalid availability target.")
        if latency_target_ms <= 0:
            raise ValidationError("Latency target must be positive.")

        self.availability_target = availability_target
        self.latency_target_ms = latency_target_ms
        self.metrics = ReliabilityMetrics()

    def record(self, latency_ms: float, successful: bool) -> None:
        if not math.isfinite(latency_ms) or latency_ms < 0:
            raise ValidationError("Latency must be finite and nonnegative.")

        self.metrics.total_requests += 1
        self.metrics.latency_samples.append(latency_ms)

        if successful:
            self.metrics.successful_requests += 1
        else:
            self.metrics.failed_requests += 1

    def evaluate(self) -> dict[str, Any]:
        metrics = self.metrics
        return {
            "availability_percent": round(metrics.availability, 4),
            "p95_latency_ms": metrics.p95_latency,
            "availability_target_met": (
                metrics.availability >= self.availability_target
            ),
            "latency_target_met": (
                metrics.p95_latency <= self.latency_target_ms
                if metrics.total_requests else True
            ),
            "error_count": metrics.failed_requests,
        }


class Organization:
    """Maps technical responsibilities to accountable teams."""

    VALID_RESPONSIBILITIES = {
        "infrastructure",
        "product",
        "security",
        "localization",
        "reliability",
        "operations",
    }

    def __init__(self):
        self.owners: dict[str, str] = {}

    def assign(self, responsibility: str, team: str) -> None:
        if responsibility not in self.VALID_RESPONSIBILITIES:
            raise ValidationError("Unknown responsibility.")
        if not team.strip():
            raise ValidationError("Team name cannot be empty.")

        self.owners[responsibility] = team

    def owner(self, responsibility: str) -> str:
        try:
            return self.owners[responsibility]
        except KeyError as exc:
            raise ValidationError("Responsibility has no assigned owner.") from exc


class ProductScalingEngine:
    def __init__(self, product: Product):
        self.product = product
        self.forecaster = DemandForecaster()
        self.autoscaler = Autoscaler()
        self.deployments = DeploymentManager()
        self.monitor = ReliabilityMonitor()
        self.localization = LocalizationService(product.regions)

    def process_demand(
        self,
        service_name: str,
        incoming_requests: int,
        growth_factor: float = 1.0,
    ) -> ScalingDecision:
        service = self.product.services.get(service_name)
        if service is None:
            raise ValidationError(f"Unknown service: {service_name}")

        if incoming_requests < 0:
            raise ValidationError("Requests cannot be negative.")

        self.product.request_history.append(incoming_requests)

        forecast = self.forecaster.forecast(
            self.product.request_history,
            growth_factor,
        )

        decision = self.autoscaler.evaluate(service, forecast)

        logger.info(
            "Scaling %s: %d -> %d replicas; utilization %.2f%%",
            service_name,
            decision.previous_replicas,
            decision.desired_replicas,
            decision.utilization,
        )

        return decision

    def evaluate_budget(self) -> dict[str, float | bool]:
        estimated = CostEstimator.estimate(self.product.services)
        projected = self.product.monthly_spend + estimated

        return {
            "current_spend": self.product.monthly_spend,
            "estimated_infrastructure_cost": round(estimated, 2),
            "projected_spend": round(projected, 2),
            "budget": self.product.monthly_budget,
            "within_budget": projected <= self.product.monthly_budget,
        }

    def report(self) -> dict[str, Any]:
        return {
            "product": self.product.name,
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "services": {
                name: {
                    "replicas": service.replicas,
                    "capacity": (
                        service.replicas * service.requests_per_replica
                    ),
                }
                for name, service in self.product.services.items()
            },
            "budget": self.evaluate_budget(),
            "reliability": self.monitor.evaluate(),
            "deployments": {
                name: status.value
                for name, status in self.deployments.deployments.items()
            },
        }


def build_demo_product() -> Product:
    regions = {
        "india": Region(
            "india", "India", "INR", "en-IN", "Asia/Kolkata",
            data_residency=True,
        ),
        "europe": Region(
            "europe", "Germany", "EUR", "de-DE", "Europe/Berlin",
        ),
        "us": Region(
            "us", "United States", "USD", "en-US", "America/New_York",
        ),
    }

    services = {
        "api": Service(
            "api", replicas=3, min_replicas=2, max_replicas=20,
            requests_per_replica=1000,
        ),
        "worker": Service(
            "worker", replicas=2, min_replicas=1, max_replicas=12,
            requests_per_replica=500,
        ),
        "database": Service(
            "database", replicas=2, min_replicas=2, max_replicas=8,
            requests_per_replica=1500,
        ),
    }

    return Product(
        product_id="PROD-001",
        name="Global Commerce Platform",
        services=services,
        regions=regions,
        monthly_budget=15000,
        monthly_spend=2500,
    )


class ScalingTests(unittest.TestCase):
    def test_scale_out(self):
        service = Service("api", 2, 1, 10, 100)
        decision = Autoscaler.evaluate(service, 500)
        self.assertGreater(decision.desired_replicas, 2)

    def test_zero_demand(self):
        service = Service("worker", 3, 1, 10, 100)
        decision = Autoscaler.evaluate(service, 0)
        self.assertEqual(decision.desired_replicas, 1)

    def test_capacity_limit(self):
        service = Service("api", 2, 1, 3, 100)
        decision = Autoscaler.evaluate(service, 1000)
        self.assertEqual(decision.desired_replicas, 3)
        self.assertGreater(decision.utilization, 100)

    def test_invalid_demand(self):
        service = Service("api", 2, 1, 5, 100)
        with self.assertRaises(ValidationError):
            Autoscaler.evaluate(service, -1)

    def test_deployment_rollback(self):
        manager = DeploymentManager()
        region = Region("india", "India", "INR", "en-IN", "Asia/Kolkata")
        result = manager.deploy("api", region, False)
        self.assertEqual(result, DeploymentStatus.ROLLED_BACK)

    def test_reliability(self):
        monitor = ReliabilityMonitor()
        monitor.record(100, True)
        monitor.record(200, False)
        self.assertEqual(monitor.metrics.total_requests, 2)
        self.assertEqual(monitor.metrics.failed_requests, 1)


def main() -> int:
    parser = argparse.ArgumentParser(description="Product scaling simulator.")
    parser.add_argument("--test", action="store_true")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()

    if args.test:
        suite = unittest.defaultTestLoader.loadTestsFromTestCase(ScalingTests)
        result = unittest.TextTestRunner(verbosity=2).run(suite)
        return 0 if result.wasSuccessful() else 1

    try:
        product = build_demo_product()
        engine = ProductScalingEngine(product)

        print("\nPRODUCT SCALING SIMULATION")

        for demand in (1200, 3500, 8500, 14000, 2500):
            decision = engine.process_demand("api", demand)
            print(json.dumps(asdict(decision), indent=2))

        for latency, success in (
            (120, True),
            (180, True),
            (240, True),
            (650, False),
            (190, True),
        ):
            engine.monitor.record(latency, success)

        engine.deployments.deploy(
            "api",
            product.regions["india"],
            health_check_passed=True,
        )

        report = engine.report()
        output = json.dumps(report, indent=2)

        print("\nFINAL REPORT")
        print(output)

        if args.output:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(output + "\n", encoding="utf-8")

        return 0

    except (ScalingError, OSError) as exc:
        logger.exception("Scaling simulation failed: %s", exc)
        return 1


if __name__ == "__main__":
    sys.exit(main())
