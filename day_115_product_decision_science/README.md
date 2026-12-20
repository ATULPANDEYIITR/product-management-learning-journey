# Day 115: Product Decision Science

## 1. Project overview

Use structured decision methods to make better product choices under uncertainty and learn from their outcomes.

This pack turns the Day 115 topic into a practical exercise. It provides independent implementations in Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. The same factor names, weights, scores, and decision rules are used across the five implementations.

## 2. Practical scenario

A product team must choose between a limited onboarding pilot, a full redesign, and no change. The alternatives have different costs, adoption probabilities, customer effects, and reversibility. The team must estimate expected value and test how uncertainty changes the decision.

The sample values are illustrative. A real decision must use traceable data, explicit assumptions, and named owners.

## 3. Learning objectives

- Decision framing defines the decision owner, alternatives, constraints, and time horizon.
- Expected value combines outcome values with their probabilities.
- Probabilities are estimates and should be calibrated against observed outcomes.
- Sensitivity analysis identifies assumptions that can reverse a decision.
- Decision trees represent sequences, branches, and information arriving over time.
- Post-decision reviews compare predicted and actual outcomes to improve future judgement.

The exercise should help you explain the decision, identify evidence, distinguish facts from assumptions, and communicate trade-offs to the people accountable for the outcome.

## 4. Assessment model

| Factor | Weight | What it evaluates |
|---|---:|---|
| Decision framing | 15% | State the decision, owner, objective, constraints, and deadline. |
| Alternative design | 15% | Compare genuinely distinct options, including defer, pilot, and do-nothing cases. |
| Probability calibration | 20% | Record probability estimates, evidence, confidence, and historical calibration. |
| Expected-value analysis | 20% | Combine possible outcomes, probabilities, costs, and time horizons transparently. |
| Uncertainty and sensitivity | 15% | Test how changes in assumptions affect the ranking of alternatives. |
| Decision feedback and learning | 15% | Review predictions against outcomes and update future estimates. |

Weights total 100%. Scores represent evidence maturity for this teaching example, not a universal industry benchmark.

## 5. Decision method

The assessment evaluates decision-process discipline. The calculator compares alternatives using expected net value from mutually exclusive outcomes whose probabilities sum to one. Expected value is not a promise: inspect the range of outcomes, downside exposure, reversibility, and value of additional information.

The common assessment validates unique non-empty factor names, positive finite weights, finite scores from 0 to 100, and boolean evidence flags. It calculates the weighted score as SUM(score × weight) divided by SUM(weight). Scores below 60 are improvement gaps. Missing evidence or a score below 35 produces BLOCK. PROCEED requires a weighted score of at least 80 and every factor at least 60. Other cases are CONDITIONAL.

## 6. Files

- day_115_product_decision_science.py: Python implementation with validation and reusable functions.
- day_115_product_decision_science.js: JavaScript implementation with matching decision rules.
- day_115_product_decision_science.cpp: C++17 implementation using fixed-size arrays.
- day_115_product_decision_science.java: Java 17 implementation using typed records.
- day_115_product_decision_science.sql: PostgreSQL assessment table, sample data, and summary view.
- README.md: Concepts, scenario, run commands, interpretation, and exercises.

No third-party packages are required.

## 7. Execution

```bash
python3 day_115_product_decision_science.py
node day_115_product_decision_science.js
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_115_product_decision_science.cpp -o assessment
./assessment
javac day_115_product_decision_science.java
java Day115ProductDecisionScience
psql -d product_management -f day_115_product_decision_science.sql
```

The SQL script creates a dedicated table, upserts the sample rows, and creates a summary view. Inspect it with:

```sql
SELECT * FROM pm_day_115_assessment_summary;
```

## 8. Interpreting results

Read the factor-level gaps as well as the overall score. A high average can conceal a critical weakness. Record the evidence source, confidence, decision owner, date, and next review. A conditional result should create a time-bound improvement plan, not an indefinite exception.

## 9. Validation and edge cases

The implementations reject blank or duplicate factor names, non-finite values, scores outside 0–100, and non-positive weights. Test missing evidence, a single severe gap, a zero or negative weight, boundary scores, and repeated SQL execution. Change one assumption at a time to understand its effect.

## 10. Product-management application

1. Decision statement and alternative set
2. Expected-value comparison with probability assumptions
3. Sensitivity and uncertainty register
4. Decision log and post-decision calibration review

Define metrics with a numerator, denominator, population, period, data source, owner, and review cadence. Pair leading indicators with lagging outcomes and document any known measurement limitations.

## 11. Limitations and responsible use

The sample values and thresholds are teaching examples. They do not prove business value, leadership effectiveness, investment returns, or decision correctness. Real use requires context-specific evidence, stakeholder review, scenario analysis, and explicit uncertainty.

## 12. Further practice

1. Replace sample values with estimates supported by your own evidence.
2. Explain the reason for each factor weight.
3. Change a critical assumption and compare the recommendation.
4. Write a decision memo with options, evidence, trade-offs, owners, and review dates.

## 13. Expected outcome

A working cross-language example and a repeatable method for connecting product decision science to measurable product outcomes and accountable decisions.
