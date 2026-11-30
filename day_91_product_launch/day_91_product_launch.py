#!/usr/bin/env python3
"""
Product Launch Management System

Models product launch strategy, readiness assessment, dependencies,
stakeholder accountability, launch gates, risk management, and execution.

Python 3.10+
Standard-library only.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, datetime, timezone
from enum import Enum
from typing import Optional
from collections import defaultdict, deque
import json
import logging
import uuid


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s"
)
logger = logging.getLogger("product_launch")


class LaunchError(Exception):
    """Base exception for launch management errors."""


class ValidationError(LaunchError):
    pass


class DependencyError(LaunchError):
    pass


class GovernanceError(LaunchError):
    pass


class LaunchStatus(Enum):
    PLANNING = "planning"
    IN_PROGRESS = "in_progress"
    READY = "ready"
    APPROVED = "approved"
    LAUNCHED = "launched"
    PAUSED = "paused"
    CANCELLED = "cancelled"
    ROLLED_BACK = "rolled_back"


class TaskStatus(Enum):
    NOT_STARTED = "not_started"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"
    BLOCKED = "blocked"


class RiskLevel(Enum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"


class GateStatus(Enum):
    PENDING = "pending"
    PASSED = "passed"
    FAILED = "failed"


@dataclass
class Stakeholder:
    stakeholder_id: str
    name: str
    role: str
    email: str
    decision_authority: bool = False

    def validate(self) -> None:
        if not self.name.strip() or not self.role.strip():
            raise ValidationError("Stakeholder name and role are required.")
        if "@" not in self.email:
            raise ValidationError("Invalid stakeholder email.")


@dataclass
class LaunchTask:
    task_id: str
    name: str
    owner_id: str
    department: str
    due_date: date
    dependencies: set[str] = field(default_factory=set)
    status: TaskStatus = TaskStatus.NOT_STARTED
    completion_percentage: int = 0

    def validate(self) -> None:
        if not self.name.strip():
            raise ValidationError("Task name cannot be empty.")
        if not 0 <= self.completion_percentage <= 100:
            raise ValidationError("Completion must be between 0 and 100.")

        if self.status == TaskStatus.COMPLETED:
            self.completion_percentage = 100

        if self.status == TaskStatus.NOT_STARTED:
            self.completion_percentage = 0


@dataclass
class Risk:
    risk_id: str
    description: str
    probability: int
    impact: int
    mitigation: str
    owner_id: str
    resolved: bool = False

    def validate(self) -> None:
        if not 1 <= self.probability <= 5:
            raise ValidationError("Probability must be between 1 and 5.")
        if not 1 <= self.impact <= 5:
            raise ValidationError("Impact must be between 1 and 5.")
        if not self.description.strip() or not self.mitigation.strip():
            raise ValidationError("Risk description and mitigation are required.")

    @property
    def score(self) -> int:
        return self.probability * self.impact

    @property
    def level(self) -> RiskLevel:
        if self.score >= 20:
            return RiskLevel.CRITICAL
        if self.score >= 12:
            return RiskLevel.HIGH
        if self.score >= 6:
            return RiskLevel.MEDIUM
        return RiskLevel.LOW


@dataclass
class ReadinessGate:
    name: str
    description: str
    mandatory: bool = True
    status: GateStatus = GateStatus.PENDING
    evidence: Optional[str] = None
    evaluated_by: Optional[str] = None

    def evaluate(self, passed: bool, evidence: str, evaluator: str) -> None:
        if not evidence.strip() or not evaluator.strip():
            raise ValidationError("Gate evidence and evaluator are required.")

        self.status = GateStatus.PASSED if passed else GateStatus.FAILED
        self.evidence = evidence
        self.evaluated_by = evaluator


@dataclass
class ProductLaunch:
    launch_id: str
    product_name: str
    target_market: str
    launch_date: date
    strategy: str
    status: LaunchStatus = LaunchStatus.PLANNING

    stakeholders: dict[str, Stakeholder] = field(default_factory=dict)
    tasks: dict[str, LaunchTask] = field(default_factory=dict)
    risks: dict[str, Risk] = field(default_factory=dict)
    gates: dict[str, ReadinessGate] = field(default_factory=dict)

    event_log: list[dict] = field(default_factory=list)

    def record(self, action: str, details: str) -> None:
        self.event_log.append({
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "action": action,
            "details": details
        })

    def add_stakeholder(self, stakeholder: Stakeholder) -> None:
        stakeholder.validate()

        if stakeholder.stakeholder_id in self.stakeholders:
            raise ValidationError("Duplicate stakeholder identifier.")

        self.stakeholders[stakeholder.stakeholder_id] = stakeholder
        self.record("STAKEHOLDER_ADDED", stakeholder.name)

    def add_task(self, task: LaunchTask) -> None:
        task.validate()

        if task.task_id in self.tasks:
            raise ValidationError("Duplicate task identifier.")

        if task.owner_id not in self.stakeholders:
            raise ValidationError("Task owner must be a registered stakeholder.")

        if task.task_id in task.dependencies:
            raise DependencyError("A task cannot depend on itself.")

        self.tasks[task.task_id] = task

        try:
            self.validate_dependencies()
        except Exception:
            del self.tasks[task.task_id]
            raise

        self.record("TASK_ADDED", task.name)

    def validate_dependencies(self) -> None:
        graph = defaultdict(list)
        indegree = {task_id: 0 for task_id in self.tasks}

        for task in self.tasks.values():
            for dependency in task.dependencies:
                if dependency not in self.tasks:
                    raise DependencyError(
                        f"Unknown dependency {dependency} for {task.task_id}"
                    )

                graph[dependency].append(task.task_id)
                indegree[task.task_id] += 1

        queue = deque(
            task_id for task_id, degree in indegree.items() if degree == 0
        )

        visited = 0

        while queue:
            current = queue.popleft()
            visited += 1

            for dependent in graph[current]:
                indegree[dependent] -= 1
                if indegree[dependent] == 0:
                    queue.append(dependent)

        if visited != len(self.tasks):
            raise DependencyError("Circular task dependency detected.")

    def execution_order(self) -> list[str]:
        self.validate_dependencies()

        graph = defaultdict(list)
        indegree = {task_id: 0 for task_id in self.tasks}

        for task in self.tasks.values():
            for dependency in task.dependencies:
                graph[dependency].append(task.task_id)
                indegree[task.task_id] += 1

        queue = deque(
            sorted(
                task_id for task_id, degree in indegree.items()
                if degree == 0
            )
        )

        result = []

        while queue:
            current = queue.popleft()
            result.append(current)

            for dependent in sorted(graph[current]):
                indegree[dependent] -= 1
                if indegree[dependent] == 0:
                    queue.append(dependent)

        return result

    def start_task(self, task_id: str) -> None:
        task = self.tasks[task_id]

        if task.status == TaskStatus.COMPLETED:
            raise GovernanceError("Completed tasks cannot be restarted.")

        incomplete = [
            dependency
            for dependency in task.dependencies
            if self.tasks[dependency].status != TaskStatus.COMPLETED
        ]

        if incomplete:
            raise DependencyError(
                f"Task blocked by incomplete dependencies: {incomplete}"
            )

        task.status = TaskStatus.IN_PROGRESS
        task.completion_percentage = max(1, task.completion_percentage)
        self.record("TASK_STARTED", task.name)

    def complete_task(self, task_id: str) -> None:
        task = self.tasks[task_id]

        incomplete = [
            dependency
            for dependency in task.dependencies
            if self.tasks[dependency].status != TaskStatus.COMPLETED
        ]

        if incomplete:
            raise DependencyError("Dependencies are incomplete.")

        task.status = TaskStatus.COMPLETED
        task.completion_percentage = 100
        self.record("TASK_COMPLETED", task.name)

    def add_risk(self, risk: Risk) -> None:
        risk.validate()

        if risk.owner_id not in self.stakeholders:
            raise ValidationError("Risk owner is not registered.")

        if risk.risk_id in self.risks:
            raise ValidationError("Duplicate risk identifier.")

        self.risks[risk.risk_id] = risk
        self.record("RISK_REGISTERED", risk.description)

    def add_gate(self, gate: ReadinessGate) -> None:
        if gate.name in self.gates:
            raise ValidationError("Duplicate readiness gate.")

        self.gates[gate.name] = gate
        self.record("GATE_CREATED", gate.name)

    def evaluate_gate(
        self,
        name: str,
        passed: bool,
        evidence: str,
        evaluator_id: str
    ) -> None:
        if evaluator_id not in self.stakeholders:
            raise GovernanceError("Evaluator is not a registered stakeholder.")

        gate = self.gates[name]
        gate.evaluate(
            passed=passed,
            evidence=evidence,
            evaluator=self.stakeholders[evaluator_id].name
        )

        self.record(
            "GATE_EVALUATED",
            f"{name}: {gate.status.value}"
        )

    def readiness_report(self) -> dict:
        completed_tasks = sum(
            task.status == TaskStatus.COMPLETED
            for task in self.tasks.values()
        )

        task_count = len(self.tasks)

        completion = (
            completed_tasks / task_count * 100
            if task_count else 0
        )

        mandatory_gates = [
            gate for gate in self.gates.values() if gate.mandatory
        ]

        failed_gates = [
            gate.name for gate in mandatory_gates
            if gate.status != GateStatus.PASSED
        ]

        unresolved_risks = [
            risk for risk in self.risks.values()
            if not risk.resolved
        ]

        critical_risks = [
            risk.risk_id for risk in unresolved_risks
            if risk.level == RiskLevel.CRITICAL
        ]

        high_risks = [
            risk.risk_id for risk in unresolved_risks
            if risk.level == RiskLevel.HIGH
        ]

        return {
            "product": self.product_name,
            "task_completion_percentage": round(completion, 2),
            "completed_tasks": completed_tasks,
            "total_tasks": task_count,
            "failed_or_pending_mandatory_gates": failed_gates,
            "critical_risks": critical_risks,
            "high_risks": high_risks,
            "unresolved_risk_count": len(unresolved_risks),
            "ready": (
                completion == 100
                and not failed_gates
                and not critical_risks
                and not high_risks
            )
        }

    def approve_launch(self, approver_id: str) -> None:
        approver = self.stakeholders.get(approver_id)

        if approver is None or not approver.decision_authority:
            raise GovernanceError("Authorized launch approval is required.")

        if self.status not in (
            LaunchStatus.PLANNING,
            LaunchStatus.IN_PROGRESS,
            LaunchStatus.READY
        ):
            raise GovernanceError("Launch cannot be approved in its current state.")

        report = self.readiness_report()

        if not report["ready"]:
            raise GovernanceError(
                f"Launch readiness requirements not met: {report}"
            )

        self.status = LaunchStatus.APPROVED
        self.record("LAUNCH_APPROVED", approver.name)

    def launch(self) -> None:
        if self.status != LaunchStatus.APPROVED:
            raise GovernanceError("Only an approved launch can proceed.")

        if self.launch_date > date.today():
            raise GovernanceError("Scheduled launch date has not arrived.")

        self.status = LaunchStatus.LAUNCHED
        self.record("PRODUCT_LAUNCHED", self.product_name)

    def pause(self, reason: str) -> None:
        if self.status not in (
            LaunchStatus.IN_PROGRESS,
            LaunchStatus.READY,
            LaunchStatus.APPROVED,
            LaunchStatus.LAUNCHED
        ):
            raise GovernanceError("Launch cannot be paused from this state.")

        if not reason.strip():
            raise ValidationError("Pause reason is required.")

        self.status = LaunchStatus.PAUSED
        self.record("LAUNCH_PAUSED", reason)

    def rollback(self, reason: str) -> None:
        if self.status != LaunchStatus.LAUNCHED:
            raise GovernanceError("Only a launched product can be rolled back.")

        if not reason.strip():
            raise ValidationError("Rollback reason is required.")

        self.status = LaunchStatus.ROLLED_BACK
        self.record("LAUNCH_ROLLED_BACK", reason)

    def save_report(self, filename: str) -> None:
        report = {
            "launch_id": self.launch_id,
            "product_name": self.product_name,
            "target_market": self.target_market,
            "launch_date": self.launch_date.isoformat(),
            "status": self.status.value,
            "readiness": self.readiness_report(),
            "execution_order": self.execution_order(),
            "stakeholders": [
                vars(stakeholder)
                for stakeholder in self.stakeholders.values()
            ],
            "event_log": self.event_log
        }

        # Use controlled output paths and avoid writing sensitive credentials.
        with open(filename, "w", encoding="utf-8") as file:
            json.dump(report, file, indent=2, default=str)


def demonstrate() -> None:
    launch = ProductLaunch(
        launch_id=str(uuid.uuid4()),
        product_name="MarketPrism Analytics",
        target_market="India",
        launch_date=date.today(),
        strategy="Controlled B2B release with staged customer onboarding"
    )

    stakeholders = [
        Stakeholder("S1", "Product Manager", "Product", "pm@example.com", True),
        Stakeholder("S2", "Engineering Lead", "Engineering", "eng@example.com"),
        Stakeholder("S3", "Security Lead", "Security", "security@example.com"),
        Stakeholder("S4", "Marketing Lead", "Marketing", "marketing@example.com"),
        Stakeholder("S5", "Operations Lead", "Operations", "ops@example.com")
    ]

    for stakeholder in stakeholders:
        launch.add_stakeholder(stakeholder)

    tasks = [
        LaunchTask("T1", "Product requirements approval", "S1",
                   "Product", date.today()),
        LaunchTask("T2", "Production deployment", "S2",
                   "Engineering", date.today(), {"T1"}),
        LaunchTask("T3", "Security assessment", "S3",
                   "Security", date.today(), {"T2"}),
        LaunchTask("T4", "Marketing campaign preparation", "S4",
                   "Marketing", date.today(), {"T1"}),
        LaunchTask("T5", "Operational readiness validation", "S5",
                   "Operations", date.today(), {"T2", "T3", "T4"})
    ]

    for task in tasks:
        launch.add_task(task)

    launch.add_risk(
        Risk(
            "R1",
            "Unexpected production traffic",
            3,
            4,
            "Load testing, autoscaling and rollback monitoring",
            "S2"
        )
    )

    launch.add_risk(
        Risk(
            "R2",
            "Unauthorized access to customer information",
            2,
            5,
            "Access reviews, encryption and security testing",
            "S3"
        )
    )

    gates = [
        ReadinessGate("PRODUCT", "Product requirements and scope verified"),
        ReadinessGate("TECHNICAL", "Deployment and monitoring verified"),
        ReadinessGate("SECURITY", "Security assessment completed"),
        ReadinessGate("MARKETING", "Launch communication approved"),
        ReadinessGate("OPERATIONS", "Support and incident procedures ready")
    ]

    for gate in gates:
        launch.add_gate(gate)

    print("\nDEPENDENCY EXECUTION ORDER")

    for task_id in launch.execution_order():
        task = launch.tasks[task_id]
        print(f"{task_id}: {task.name}")

    print("\nEXECUTING TASKS")

    for task_id in launch.execution_order():
        launch.start_task(task_id)
        launch.complete_task(task_id)

    for gate_name in launch.gates:
        launch.evaluate_gate(
            gate_name,
            True,
            f"Verified evidence for {gate_name}",
            "S1"
        )

    print("\nREADINESS REPORT")
    print(json.dumps(launch.readiness_report(), indent=2))

    launch.approve_launch("S1")
    launch.launch()

    print("\nFINAL STATUS:", launch.status.value)

    launch.save_report("product_launch_report.json")

    # Validate dependency-cycle detection.
    try:
        launch.add_task(
            LaunchTask(
                "T6", "Circular dependency test", "S1",
                "Product", date.today(), {"T6"}
            )
        )
    except DependencyError as error:
        print("\nEXPECTED VALIDATION ERROR:", error)

    # Validate that an unapproved launch cannot be repeated.
    try:
        launch.launch()
    except GovernanceError as error:
        print("EXPECTED STATE ERROR:", error)


if __name__ == "__main__":
    demonstrate()
