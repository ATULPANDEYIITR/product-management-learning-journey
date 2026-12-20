# Day 119: Product Management Capstone

## 1. Project overview

Integrate product strategy, customer discovery, economics, experience design, engineering delivery, analytics, go-to-market, and governance into one coherent product plan.

This pack provides a practical exercise with independent implementations in Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. The same weighted factors and decision thresholds are used across languages.

## 2. Scenario

Complete the VendorFlow capstone. Move from a validated procurement workflow problem to a launchable product strategy with business model, MVP, roadmap, operating metrics, risk controls, and a 90-day execution plan. Explain why the product should be built, for whom, and how outcomes will be measured.

All data is illustrative. Use real evidence and document assumptions before making an actual product or investment decision.

## 3. Learning objectives

- Strategy: define the target segment, problem, differentiated value, strategic choices, and explicit non-goals.
- Discovery: use interviews, journey evidence, market alternatives, and assumption tests to validate demand.
- Business model: define the buyer, pricing metric, packaging, variable costs, expected margin, and retention assumptions.
- Experience and technology: describe critical workflows, permissions, integrations, data model, reliability, and accessibility.
- Execution: write a PRD, prioritize a dependency-aware backlog, set outcome milestones, and establish delivery ownership.
- Growth and analytics: define activation, time-to-value, engagement, retention, expansion, and guardrail metrics.
- Governance: document privacy, security, support, incident ownership, decision rights, and release criteria.

## 5A. Product case artifacts

**Product:** VendorFlow, a fictional supplier collaboration product for procurement teams and their suppliers.

**Problem hypothesis:** Purchase-order coordination through disconnected email and spreadsheet workflows creates poor status visibility, manual follow-up, inconsistent records, and avoidable exceptions.

**Initial users:** Procurement manager, operational buyer, supplier account owner, and supplier operations contact.

**MVP workflow:** A buyer invites a supplier, the supplier securely activates an account, both parties view permitted purchase-order details, the supplier acknowledges or updates status, users exchange supporting documents, and the system records auditable events.

**Proposed MVP scope:** Tenant-aware accounts, role-based permissions, supplier invitations, purchase-order status, document exchange, notifications, activity history, basic reporting, and support escalation.

**Non-goals for the first release:** Full ERP replacement, complex demand planning, predictive supplier scoring, autonomous purchasing, and custom integrations for every customer.

**Outcome measures:** Supplier activation rate, time to first supplier acknowledgement, percentage of orders updated on time, exception rate, weekly active buyer/supplier pairs, and pilot retention. Every measure needs a definition, baseline, segment, time window, owner, and data source.

**90-day sequence:** Days 1–30 validate workflows and prototype the critical journey; Days 31–60 deliver the tenant-safe MVP and run a controlled pilot; Days 61–90 improve activation and workflow reliability, then decide whether to expand.


## 6. Assessment factors

| Factor | Weight | What it evaluates |
|---|---:|---|
| Vision and strategy | 15% | Connect a focused customer problem to strategic choices and measurable outcomes. |
| Discovery and customer evidence | 15% | Support the problem and segment choices with research and validated assumptions. |
| Business model and economics | 15% | Explain buyer value, pricing, cost drivers, margin, acquisition, and retention assumptions. |
| Experience and requirements | 10% | Define essential workflows, accessibility, requirements, and acceptance criteria. |
| Roadmap and execution | 15% | Show sequencing, dependencies, capacity, ownership, and delivery risks. |
| Analytics and growth | 15% | Define outcome metrics, funnels, retention, experiments, and guardrails. |
| GTM and adoption | 10% | Plan positioning, pilot onboarding, sales enablement, support, and expansion. |
| Governance and leadership | 5% | Set decision rights, security and privacy controls, review cadence, and accountability. |

Weights total 100%. Factor scores represent evidence maturity in the example, not a universal benchmark.

## 7. Decision method

The capstone gate score checks whether the complete plan has evidence across strategy, discovery, economics, delivery, measurement, adoption, and governance. The plan is ready for review only when every critical assumption, owner, metric, and release dependency is visible; a high average alone is insufficient.

The shared assessment validates unique non-empty factor names, positive finite weights, scores from 0 to 100, and evidence flags. Weighted score = SUM(score × weight) / SUM(weight). Scores below 60 are improvement gaps. Missing evidence or any score below 35 produces BLOCK. PROCEED requires a score of at least 80 and every factor at least 60. Otherwise the result is CONDITIONAL.

## 8. Implementation files

- day_119_product_management_capstone.py: Python validation, weighted scoring, and topic-specific calculation.
- day_119_product_management_capstone.js: JavaScript implementation with the same model.
- day_119_product_management_capstone.cpp: C++17 fixed-array assessment.
- day_119_product_management_capstone.java: Java 17 typed-record assessment.
- day_119_product_management_capstone.sql: PostgreSQL data model, sample rows, summary view, and topic query.
- README.md: learning objectives, scenario, execution, and exercises.

No third-party packages are required.

## 9. Run the examples

```bash
python3 day_119_product_management_capstone.py
node day_119_product_management_capstone.js
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_119_product_management_capstone.cpp -o assessment
./assessment
javac day_119_product_management_capstone.java
java Day119ProductManagementCapstone
psql -d product_management -f day_119_product_management_capstone.sql
```

Inspect the SQL assessment with:

```sql
SELECT * FROM pm_day_119_assessment_summary;
```

## 10. Interpretation and edge cases

Review factor-level evidence, not only the total. Test missing evidence, duplicate names, non-finite numbers, boundary scores, invalid weights, and repeated SQL execution. For estimates and forecasts, vary one assumption at a time and record the sensitivity.

## 11. Product-management application

1. Integrated product strategy and opportunity brief
2. Business model, product requirements, and MVP design
3. Roadmap, capacity plan, and cross-functional operating model
4. Metrics dashboard specification, GTM plan, and governance pack

For each action capture a clear owner, expected outcome, target date, dependency, data source, and verification method. Keep decisions and assumptions discoverable.

## 12. Limitations and responsible use

All sample scores, thresholds, and calculations are educational. They do not establish product-market fit, investment approval, compliance, or a guaranteed business outcome. Real decisions require validated data, context-specific criteria, scenario analysis, and stakeholder review.

## 13. Further practice

1. Replace sample scores with evidence from a real or carefully constructed case.
2. Explain and defend the factor weights.
3. Identify the most important assumption that could reverse the decision.
4. Produce a concise decision memo with options, evidence, trade-offs, owners, and review dates.

## 14. Expected outcome

A working cross-language example and a structured way to connect product management capstone with measurable value, explicit assumptions, and accountable execution.
