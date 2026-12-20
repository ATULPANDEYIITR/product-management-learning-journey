# Day 109: Product Security

## 1. Project overview

Build security into product discovery, architecture, development, testing, deployment, and operations.

This learning pack turns the Day 109 topic into a practical product-management exercise. It contains independent implementations in Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. All examples use the same sample factors so the decision logic can be compared across languages.

## 2. Practical scenario

A SaaS team is adding file sharing and third-party integrations. Review secure defaults, data minimization, dependency risk, security testing, and incident response before enabling the feature for all tenants.

The values are illustrative. Replace them with current, traceable product evidence before using the approach in a real business decision.

## 3. Learning objectives

- Secure-by-design requirements should begin in discovery.
- Privacy by design covers minimization, purpose, access, retention, and deletion.
- A secure development lifecycle makes security work part of normal delivery.
- Attack-surface reduction includes secure defaults, secrets handling, and dependency hygiene.
- Risk-based testing may combine code review, SAST, DAST, dependency scans, and penetration tests.
- Security telemetry, response ownership, disclosure, and post-release monitoring complete the lifecycle.

You should be able to state the decision, identify evidence requirements, separate assumptions from facts, and communicate trade-offs to stakeholders.

## 4. Assessment factors

| Factor | Weight | What it evaluates |
|---|---:|---|
| Secure architecture | 20% | Use trust boundaries, secure defaults, least privilege, and a minimized attack surface. |
| Privacy by design | 15% | Define purpose, data minimization, access, retention, and deletion controls. |
| Secure development lifecycle | 20% | Integrate threat review, secure coding, code review, and security sign-off. |
| Security testing | 15% | Use risk-based tests and verify findings are fixed before release. |
| Dependency and supply-chain security | 15% | Track dependencies, provenance, known vulnerabilities, and update ownership. |
| Incident response | 15% | Maintain detection, triage, containment, recovery, and customer communication. |

Weights total 100%. A score represents evidence maturity in this teaching example. It is not a universal industry benchmark.

## 5. Decision method

This maturity review covers the full product lifecycle rather than treating a scan as proof of security. Severe gaps are escalated before release, and every claim should have traceable evidence.

The common algorithm validates unique factor names, positive weights, finite scores from 0 to 100, and evidence flags. It calculates the weighted score as the sum of score multiplied by weight divided by total weight. Scores below 60 are improvement gaps. Missing evidence or any score below 35 produces BLOCK. PROCEED requires a weighted score of at least 80 and every factor at least 60. Other cases produce CONDITIONAL.

## 6. Implementation files

- day_109_product_security.py: Python implementation with reusable validation and assessment functions.
- day_109_product_security.js: Node.js implementation using matching factors and thresholds.
- day_109_product_security.cpp: C++17 implementation using fixed-size arrays and numeric validation.
- day_109_product_security.java: Java 17 implementation using typed factor records.
- day_109_product_security.sql: PostgreSQL table, demonstration records, and a summary view.
- README.md: concepts, scenario, execution steps, interpretation, and exercises.

The code uses standard language features and does not require external packages.

## 7. Execution instructions

Run from this directory:

```bash
python3 day_109_product_security.py
node day_109_product_security.js
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_109_product_security.cpp -o assessment
./assessment
javac day_109_product_security.java
java Day109ProductSecurity
psql -d product_management -f day_109_product_security.sql
```

The SQL script creates a day-specific table, upserts the sample assessment, and creates a summary view. Inspect it with:

```sql
SELECT * FROM pm_day_109_assessment_summary;
```

## 8. Interpreting the result

Read each factor as well as the overall score. A high average can hide a critical weakness. Missing evidence is not proof that a control or capability exists. Convert each gap into an action with an owner, due date, dependency, and verification method.

## 9. Validation and edge cases

The implementations reject blank or duplicate factor names, non-finite values, scores outside 0–100, and non-positive weights. Practice missing evidence, a single weak factor, zero or negative weights, scores at exactly 0 or 100, and repeated SQL execution. Change weights and explain the effect on the decision.

## 10. Product-management application

1. Secure-by-design checklist
2. Privacy and data-lifecycle requirements
3. Security test plan and evidence register
4. Release checklist with residual risks and owners

Define each metric with its numerator, denominator, population, time window, data source, owner, and review cadence. Do not treat an activity count as proof of customer or business outcomes.

## 11. Limitations and responsible use

Scores and thresholds are educational examples. Real decisions require context-specific criteria, traceable evidence, stakeholder review, and explicit uncertainty. A numerical score is a discussion aid, not a guarantee of product success, security, profitability, or compliance.

## 12. Further practice

1. Replace two sample values with evidence-based estimates.
2. Explain why each factor weight is appropriate for the product.
3. Introduce one severe gap and observe how the recommendation changes.
4. Write a one-page decision note covering evidence, trade-offs, owners, and the next review date.

## 13. Expected outcome

A working cross-language example and a repeatable way to connect product security concepts to product decisions, measurable evidence, and accountable follow-up.
