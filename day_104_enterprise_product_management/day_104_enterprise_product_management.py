#!/usr/bin/env python3
"""Enterprise Product Management and Governance System.

Features:
- Enterprise requirement management
- Role-based access control (RBAC)
- Security classification and validation
- Compliance framework mapping
- Integration management
- Immutable-style audit event history
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import uuid
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from enum import Enum
from typing import Any


class Role(str, Enum):
    ADMIN = "ADMIN"
    PRODUCT_MANAGER = "PRODUCT_MANAGER"
    SECURITY_OFFICER = "SECURITY_OFFICER"
    COMPLIANCE_OFFICER = "COMPLIANCE_OFFICER"
    DEVELOPER = "DEVELOPER"
    VIEWER = "VIEWER"


class Classification(str, Enum):
    PUBLIC = "PUBLIC"
    INTERNAL = "INTERNAL"
    CONFIDENTIAL = "CONFIDENTIAL"
    RESTRICTED = "RESTRICTED"


class Status(str, Enum):
    DRAFT = "DRAFT"
    UNDER_REVIEW = "UNDER_REVIEW"
    APPROVED = "APPROVED"
    IMPLEMENTED = "IMPLEMENTED"
    REJECTED = "REJECTED"


@dataclass
class User:
    user_id: str
    name: str
    role: Role
    active: bool = True


@dataclass
class Requirement:
    requirement_id: str
    title: str
    description: str
    owner_id: str
    classification: Classification
    status: Status
    priority: int
    compliance: list[str] = field(default_factory=list)
    version: int = 1
    created_at: str = field(
        default_factory=lambda: datetime.now(timezone.utc).isoformat()
    )


@dataclass
class Integration:
    integration_id: str
    name: str
    endpoint: str
    owner_id: str
    active: bool = True


class GovernanceError(Exception):
    pass


class EnterpriseProductManager:
    PERMISSIONS = {
        Role.ADMIN: {"*"},
        Role.PRODUCT_MANAGER: {
            "requirement.create", "requirement.update",
            "requirement.submit", "requirement.approve",
            "integration.create", "requirement.read"
        },
        Role.SECURITY_OFFICER: {
            "requirement.read", "requirement.security",
            "integration.create"
        },
        Role.COMPLIANCE_OFFICER: {
            "requirement.read", "requirement.compliance",
            "requirement.approve"
        },
        Role.DEVELOPER: {
            "requirement.read", "requirement.implement"
        },
        Role.VIEWER: {"requirement.read"}
    }

    FRAMEWORKS = {
        "ISO27001", "SOC2", "GDPR", "NIST",
        "HIPAA", "PCI_DSS"
    }

    def __init__(self):
        self.users: dict[str, User] = {}
        self.requirements: dict[str, Requirement] = {}
        self.integrations: dict[str, Integration] = {}
        self.audit_log: list[dict[str, Any]] = []

    def _audit(self, actor: User, action: str, resource: str):
        self.audit_log.append({
            "event_id": str(uuid.uuid4()),
            "actor_id": actor.user_id,
            "action": action,
            "resource": resource,
            "timestamp": datetime.now(timezone.utc).isoformat()
        })

    def _authorize(self, user: User, permission: str):
        if not user.active:
            raise GovernanceError("Inactive user cannot perform operations.")

        allowed = self.PERMISSIONS[user.role]
        if "*" not in allowed and permission not in allowed:
            raise GovernanceError(
                f"Access denied: {user.role.value} cannot perform {permission}."
            )

    def register_user(self, name: str, role: Role) -> User:
        if not isinstance(name, str) or not name.strip() or len(name) > 100:
            raise ValueError("User name must contain 1-100 characters.")

        user = User(str(uuid.uuid4()), name.strip(), role)
        self.users[user.user_id] = user
        self._audit(user, "USER_REGISTERED", user.user_id)
        return user

    def create_requirement(
        self,
        actor: User,
        title: str,
        description: str,
        priority: int,
        classification: Classification,
        compliance: list[str] | None = None
    ) -> Requirement:
        self._authorize(actor, "requirement.create")

        if not isinstance(title, str) or not title.strip() or len(title) > 200:
            raise ValueError("Title must contain 1-200 characters.")

        if not isinstance(description, str) or not description.strip():
            raise ValueError("Description cannot be empty.")

        if len(description) > 5000:
            raise ValueError("Description exceeds 5000 characters.")

        if type(priority) is not int or not 1 <= priority <= 5:
            raise ValueError("Priority must be an integer between 1 and 5.")

        compliance = compliance or []
        if not isinstance(compliance, list):
            raise ValueError("Compliance must be a list.")

        if len(compliance) > 20 or any(
            not isinstance(item, str) for item in compliance
        ):
            raise ValueError("Invalid compliance mapping.")

        if len(set(compliance)) != len(compliance):
            raise ValueError("Duplicate compliance frameworks.")

        invalid = set(compliance) - self.FRAMEWORKS
        if invalid:
            raise ValueError(f"Unsupported frameworks: {sorted(invalid)}")

        requirement = Requirement(
            requirement_id=str(uuid.uuid4()),
            title=title.strip(),
            description=description.strip(),
            owner_id=actor.user_id,
            classification=classification,
            status=Status.DRAFT,
            priority=priority,
            compliance=compliance
        )

        self.requirements[requirement.requirement_id] = requirement
        self._audit(actor, "REQUIREMENT_CREATED", requirement.requirement_id)
        return requirement

    def update_requirement(
        self,
        actor: User,
        requirement_id: str,
        title: str | None = None,
        description: str | None = None,
        priority: int | None = None
    ):
        self._authorize(actor, "requirement.update")
        requirement = self._get_requirement(requirement_id)

        if actor.role != Role.ADMIN and requirement.owner_id != actor.user_id:
            raise GovernanceError("Only the owner or administrator can update.")

        if requirement.status not in (Status.DRAFT, Status.REJECTED):
            raise GovernanceError("Only draft or rejected requirements are editable.")

        if title is not None:
            if not isinstance(title, str) or not title.strip() or len(title) > 200:
                raise ValueError("Invalid title.")
            requirement.title = title.strip()

        if description is not None:
            if not isinstance(description, str) or not description.strip() or len(description) > 5000:
                raise ValueError("Invalid description.")
            requirement.description = description.strip()

        if priority is not None:
            if type(priority) is not int or not 1 <= priority <= 5:
                raise ValueError("Priority must be between 1 and 5.")
            requirement.priority = priority

        requirement.version += 1
        self._audit(actor, "REQUIREMENT_UPDATED", requirement_id)

    def submit_requirement(self, actor: User, requirement_id: str):
        self._authorize(actor, "requirement.submit")
        requirement = self._get_requirement(requirement_id)

        if requirement.owner_id != actor.user_id and actor.role != Role.ADMIN:
            raise GovernanceError("Only the owner can submit the requirement.")

        if requirement.status not in (Status.DRAFT, Status.REJECTED):
            raise GovernanceError("Requirement cannot be submitted in this state.")

        requirement.status = Status.UNDER_REVIEW
        requirement.version += 1
        self._audit(actor, "REQUIREMENT_SUBMITTED", requirement_id)

    def approve_requirement(self, actor: User, requirement_id: str):
        self._authorize(actor, "requirement.approve")
        requirement = self._get_requirement(requirement_id)

        if actor.user_id == requirement.owner_id and actor.role != Role.ADMIN:
            raise GovernanceError("Owners cannot approve their own requirements.")

        if requirement.status != Status.UNDER_REVIEW:
            raise GovernanceError("Requirement must be under review.")

        requirement.status = Status.APPROVED
        requirement.version += 1
        self._audit(actor, "REQUIREMENT_APPROVED", requirement_id)

    def change_classification(
        self, actor: User, requirement_id: str,
        classification: Classification
    ):
        self._authorize(actor, "requirement.security")
        requirement = self._get_requirement(requirement_id)

        requirement.classification = classification
        requirement.version += 1
        self._audit(actor, "CLASSIFICATION_CHANGED", requirement_id)

    def map_compliance(
        self, actor: User, requirement_id: str, frameworks: list[str]
    ):
        self._authorize(actor, "requirement.compliance")
        if not isinstance(frameworks, list):
            raise ValueError("Frameworks must be a list.")

        if len(frameworks) > 20 or len(set(frameworks)) != len(frameworks):
            raise ValueError("Invalid or duplicate framework mappings.")

        invalid = set(frameworks) - self.FRAMEWORKS
        if invalid:
            raise ValueError(f"Unsupported frameworks: {sorted(invalid)}")

        requirement = self._get_requirement(requirement_id)
        requirement.compliance = list(frameworks)
        requirement.version += 1
        self._audit(actor, "COMPLIANCE_MAPPED", requirement_id)

    def implement_requirement(self, actor: User, requirement_id: str):
        self._authorize(actor, "requirement.implement")
        requirement = self._get_requirement(requirement_id)

        if requirement.status != Status.APPROVED:
            raise GovernanceError("Only approved requirements can be implemented.")

        requirement.status = Status.IMPLEMENTED
        requirement.version += 1
        self._audit(actor, "REQUIREMENT_IMPLEMENTED", requirement_id)

    def register_integration(
        self, actor: User, name: str, endpoint: str
    ) -> Integration:
        self._authorize(actor, "integration.create")

        if not isinstance(name, str) or not name.strip() or len(name) > 100:
            raise ValueError("Invalid integration name.")

        if not isinstance(endpoint, str) or len(endpoint) > 2048:
            raise ValueError("Invalid endpoint.")

        if not re.fullmatch(r"https://[A-Za-z0-9.-]+(?::[0-9]{1,5})?(?:/[^\s]*)?", endpoint):
            raise ValueError("Integrations must use a valid HTTPS endpoint.")

        integration = Integration(
            str(uuid.uuid4()), name.strip(), endpoint, actor.user_id
        )

        self.integrations[integration.integration_id] = integration
        self._audit(actor, "INTEGRATION_REGISTERED", integration.integration_id)
        return integration

    def get_requirement(self, actor: User, requirement_id: str):
        self._authorize(actor, "requirement.read")
        requirement = self._get_requirement(requirement_id)

        clearance = {
            Classification.PUBLIC: 1,
            Classification.INTERNAL: 2,
            Classification.CONFIDENTIAL: 3,
            Classification.RESTRICTED: 4
        }

        role_clearance = {
            Role.ADMIN: 4,
            Role.PRODUCT_MANAGER: 3,
            Role.SECURITY_OFFICER: 4,
            Role.COMPLIANCE_OFFICER: 3,
            Role.DEVELOPER: 2,
            Role.VIEWER: 1
        }

        if role_clearance[actor.role] < clearance[requirement.classification]:
            raise GovernanceError("Insufficient security clearance.")

        return asdict(requirement)

    def _get_requirement(self, requirement_id: str) -> Requirement:
        if not isinstance(requirement_id, str):
            raise ValueError("Invalid requirement ID.")

        requirement = self.requirements.get(requirement_id)
        if requirement is None:
            raise GovernanceError("Requirement not found.")

        return requirement

    def report(self, actor: User) -> dict[str, Any]:
        self._authorize(actor, "requirement.read")
        counts = {status.value: 0 for status in Status}

        for requirement in self.requirements.values():
            counts[requirement.status.value] += 1

        return {
            "total_requirements": len(self.requirements),
            "status_distribution": counts,
            "total_integrations": len(self.integrations),
            "audit_events": len(self.audit_log)
        }


def run_demo():
    manager = EnterpriseProductManager()

    admin = manager.register_user("Enterprise Administrator", Role.ADMIN)
    product = manager.register_user("Product Manager", Role.PRODUCT_MANAGER)
    security = manager.register_user("Security Officer", Role.SECURITY_OFFICER)
    compliance = manager.register_user("Compliance Officer", Role.COMPLIANCE_OFFICER)
    developer = manager.register_user("Development Engineer", Role.DEVELOPER)

    requirement = manager.create_requirement(
        product,
        "Centralized Identity Management",
        "Implement enterprise SSO, MFA, access control and identity auditing.",
        5,
        Classification.CONFIDENTIAL,
        ["ISO27001", "SOC2", "GDPR"]
    )

    manager.submit_requirement(product, requirement.requirement_id)
    manager.approve_requirement(security, requirement.requirement_id)
    manager.implement_requirement(developer, requirement.requirement_id)

    manager.map_compliance(
        compliance, requirement.requirement_id,
        ["ISO27001", "SOC2", "GDPR", "NIST"]
    )

    manager.register_integration(
        admin, "Enterprise Identity Provider",
        "https://identity.example.com/api/v1"
    )

    print(json.dumps({
        "requirement": manager.get_requirement(admin, requirement.requirement_id),
        "report": manager.report(admin),
        "audit_log": manager.audit_log
    }, indent=2, default=lambda obj: obj.value if isinstance(obj, Enum) else str(obj)))


def main():
    parser = argparse.ArgumentParser(
        description="Enterprise Product Management Governance Engine"
    )
    parser.add_argument("--demo", action="store_true", help="Run demonstration")
    args = parser.parse_args()

    if not args.demo:
        parser.print_help()
        return

    try:
        run_demo()
    except (GovernanceError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
