# Day 111: Product Portfolio Management

## 1. Project overview

Manage multiple products and investments as a connected portfolio instead of optimizing each product in isolation.

This learning pack turns the Day 111 topic into a practical product-management exercise. It contains independent implementations in Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. All examples use the same sample factors so the decision logic can be compared across languages.

## 2. Practical scenario

A company has a mature revenue product, a growth-stage platform, and two experiments competing for engineering capacity. Balance strategic fit, customer value, financial contribution, risk, dependencies, and cannibalization.

The values are illustrative. Replace them with current, traceable product evidence before using the approach in a real business decision.

## 3. Learning objectives

- Portfolio strategy translates company choices into product investment roles.
- Portfolio reviews compare value, effort, risk, and strategic fit consistently.
- Capacity allocation accounts for shared teams, dependencies, and operating commitments.
- Cannibalization can be healthy when it protects customers or moves demand to a better offer.
- Portfolio balance considers core optimization, adjacent opportunities, and longer-term bets.
- Governance defines investment thresholds, review cadence, and stop-or-scale decisions.

You should be able to state the decision, identify evidence requirements, separate assumptions from facts, and communicate trade-offs to stakeholders.

## 4. Assessment factors

| Factor | Weight | What it evaluates |
|---|---:|---|
| Strategic alignment | 20% | Assess fit with company strategy and the portfolio's intended role. |
| Customer and market value | 15% | Estimate customer outcomes, demand, differentiation, and evidence of need. |
| Financial contribution | 20% | Compare revenue quality, margin, investment needs, and expected return. |
| Execution feasibility | 15% | Consider capacity, dependencies, delivery confidence, and operating readiness. |
| Portfolio balance | 15% | Avoid excessive concentration and distinguish core, adjacent, and exploratory bets. |
| Risk and cannibalization | 15% | Identify overlap, migration effects, concentration risk, and value transfer. |

Weights total 100%. A score represents evidence maturity in this teaching example. It is not a universal industry benchmark.

## 5. Decision method

The score summarizes portfolio-governance evidence. Python, JavaScript, and SQL rank illustrative initiatives by weighted value per effort while respecting capacity. This is a discussion aid, not a substitute for strategic or dependency analysis.

The common algorithm validates unique factor names, positive weights, finite scores from 0 to 100, and evidence flags. It calculates the weighted score as the sum of score multiplied by weight divided by total weight. Scores below 60 are improvement gaps. Missing evidence or any score below 35 produces BLOCK. PROCEED requires a weighted score of at least 80 and every factor at least 60. Other cases produce CONDITIONAL.

## 6. Implementation files

- day_111_product_portfolio_management.py: Python implementation with reusable validation and assessment functions.
- day_111_product_portfolio_management.js: Node.js implementation using matching factors and thresholds.
- day_111_product_portfolio_management.cpp: C++17 implementation using fixed-size arrays and numeric validation.
- day_111_product_portfolio_management.java: Java 17 implementation using typed factor records.
- day_111_product_portfolio_management.sql: PostgreSQL table, demonstration records, and a summary view.
- README.md: concepts, scenario, execution steps, interpretation, and exercises.

The code uses standard language features and does not require external packages.

## 7. Execution instructions

Run from this directory:

```bash
python3 day_111_product_portfolio_management.py
node day_111_product_portfolio_management.js
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_111_product_portfolio_management.cpp -o assessment
./assessment
javac day_111_product_portfolio_management.java
java Day111ProductPortfolioManagement
psql -d product_management -f day_111_product_portfolio_management.sql
```

The SQL script creates a day-specific table, upserts the sample assessment, and creates a summary view. Inspect it with:

```sql
SELECT * FROM pm_day_111_assessment_summary;
```

## 8. Interpreting the result

Read each factor as well as the overall score. A high average can hide a critical weakness. Missing evidence is not proof that a control or capability exists. Convert each gap into an action with an owner, due date, dependency, and verification method.

## 9. Validation and edge cases

The implementations reject blank or duplicate factor names, non-finite values, scores outside 0–100, and non-positive weights. Practice missing evidence, a single weak factor, zero or negative weights, scores at exactly 0 or 100, and repeated SQL execution. Change weights and explain the effect on the decision.

## 10. Product-management application

1. Portfolio inventory and product roles
2. Investment comparison and capacity-allocation view
3. Cannibalization and dependency register
4. Continue, invest, experiment, reposition, or retire recommendations

Define each metric with its numerator, denominator, population, time window, data source, owner, and review cadence. Do not treat an activity count as proof of customer or business outcomes.

## 11. Limitations and responsible use

Scores and thresholds are educational examples. Real decisions require context-specific criteria, traceable evidence, stakeholder review, and explicit uncertainty. A numerical score is a discussion aid, not a guarantee of product success, security, profitability, or compliance.

## 12. Further practice

1. Replace two sample values with evidence-based estimates.
2. Explain why each factor weight is appropriate for the product.
3. Introduce one severe gap and observe how the recommendation changes.
4. Write a one-page decision note covering evidence, trade-offs, owners, and the next review date.

## 13. Expected outcome

A working cross-language example and a repeatable way to connect product portfolio management concepts to product decisions, measurable evidence, and accountable follow-up.
