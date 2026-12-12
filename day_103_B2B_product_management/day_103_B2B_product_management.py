#!/usr/bin/env python3
"""
B2B Product Management: Enterprise Deal Readiness and Risk Assessment.

Evaluates enterprise sales opportunities using:
- Enterprise buyer identification
- Procurement completion
- Stakeholder engagement
- Contract and legal approval
- Sales pipeline stage
- Contract value and sales cycle duration
"""

import argparse
import json
import sys
from decimal import Decimal, InvalidOperation


VALID_STAGES = {
    "discovery": 0,
    "evaluation": 0,
    "proposal": 15,
    "negotiation": 15,
    "closed-won": 15,
    "closed-lost": 0
}


def parse_boolean(value):
    normalized = str(value).strip().lower()

    if normalized in {"yes", "true", "1"}:
        return True
    if normalized in {"no", "false", "0"}:
        return False

    raise ValueError("Boolean values must be yes or no.")


def assess_deal(data):
    required = {
        "account",
        "stage",
        "contract_value",
        "sales_cycle_days",
        "economic_buyer",
        "champion",
        "procurement_complete",
        "legal_approved"
    }

    missing = required - data.keys()

    if missing:
        raise ValueError(f"Missing fields: {', '.join(sorted(missing))}")

    account = str(data["account"]).strip()

    if not account or len(account) > 150:
        raise ValueError("Account name must contain 1-150 characters.")

    stage = str(data["stage"]).strip().lower()

    if stage not in VALID_STAGES:
        raise ValueError(
            f"Invalid stage. Choose: {', '.join(VALID_STAGES)}"
        )

    try:
        contract_value = Decimal(str(data["contract_value"]))
    except InvalidOperation:
        raise ValueError("Contract value must be numeric.")

    if not contract_value.is_finite() or contract_value <= 0:
        raise ValueError("Contract value must be a positive finite number.")

    try:
        sales_cycle_days = int(data["sales_cycle_days"])
    except (ValueError, TypeError):
        raise ValueError("Sales cycle must be an integer.")

    if not 1 <= sales_cycle_days <= 730:
        raise ValueError("Sales cycle must be between 1 and 730 days.")

    buyer = parse_boolean(data["economic_buyer"])
    champion = parse_boolean(data["champion"])
    procurement = parse_boolean(data["procurement_complete"])
    legal = parse_boolean(data["legal_approved"])

    if stage == "closed-lost":
        return {
            "account": account,
            "stage": stage,
            "contract_value": str(contract_value),
            "readiness_score": 0,
            "risk": "Closed Lost",
            "contract_ready": False,
            "recommendation": "Opportunity lost. Review the reasons."
        }

    score = (
        (25 if buyer else 0)
        + (20 if champion else 0)
        + (20 if procurement else 0)
        + (20 if legal else 0)
        + VALID_STAGES[stage]
    )

    risk = (
        "Low" if score >= 75
        else "Medium" if score >= 50
        else "High"
    )

    contract_ready = buyer and procurement and legal

    recommendations = []

    if not buyer:
        recommendations.append(
            "Identify and engage the economic buyer."
        )

    if not champion:
        recommendations.append(
            "Develop an internal enterprise champion."
        )

    if not procurement:
        recommendations.append(
            "Complete enterprise procurement requirements."
        )

    if not legal:
        recommendations.append(
            "Obtain legal and contractual approval."
        )

    if stage in {"discovery", "evaluation"}:
        recommendations.append(
            "Advance the opportunity through technical and business evaluation."
        )

    if sales_cycle_days >= 180:
        recommendations.append(
            "Review the extended sales cycle and identify decision blockers."
        )

    if not recommendations:
        recommendations.append(
            "Maintain stakeholder alignment and prepare for contract execution."
        )

    return {
        "account": account,
        "stage": stage,
        "contract_value": str(contract_value),
        "sales_cycle_days": sales_cycle_days,
        "readiness_score": score,
        "risk": risk,
        "contract_ready": contract_ready,
        "recommendations": recommendations
    }


def main():
    parser = argparse.ArgumentParser(
        description="B2B Enterprise Deal Readiness Assessment"
    )

    parser.add_argument("--account", required=True)
    parser.add_argument("--stage", required=True)
    parser.add_argument("--contract-value", required=True)
    parser.add_argument("--sales-cycle-days", required=True)
    parser.add_argument("--economic-buyer", required=True)
    parser.add_argument("--champion", required=True)
    parser.add_argument("--procurement-complete", required=True)
    parser.add_argument("--legal-approved", required=True)

    args = parser.parse_args()

    try:
        result = assess_deal(vars(args))
        print(json.dumps(result, indent=4))
    except (ValueError, TypeError) as error:
        print(json.dumps({"error": str(error)}, indent=4))
        sys.exit(1)


if __name__ == "__main__":
    main()
