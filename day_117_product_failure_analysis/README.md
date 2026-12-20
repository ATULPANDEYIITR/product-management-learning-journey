# Day 117: Product Failure Analysis

## 1. Project overview

Understand product failures through evidence-based, blameless analysis and convert lessons into verified corrective actions.

This pack provides a practical exercise with independent implementations in Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. The same weighted factors and decision thresholds are used across languages.

## 2. Scenario

A product launch missed adoption targets, generated support escalations, and failed to retain a pilot cohort. The review team must reconstruct the timeline, quantify customer impact, distinguish symptoms from root causes, and prioritize systemic changes.

All data is illustrative. Use real evidence and document assumptions before making an actual product or investment decision.

## 3. Learning objectives

- A blameless postmortem examines system conditions and decisions rather than searching for an individual to blame.
- Separate the original goal, expected outcomes, observed outcomes, and decision points.
- Build an evidence timeline from product analytics, customer feedback, incidents, and operational records.
- Distinguish contributing factors, root causes, and downstream symptoms.
- Prioritize corrective actions by severity, likelihood, recurrence, and ability to reduce exposure.
- Close the learning loop by assigning owners, deadlines, leading indicators, and verification tests.

## 6. Assessment factors

| Factor | Weight | What it evaluates |
|---|---:|---|
| Problem framing | 15% | Define the failed outcome, affected population, timeframe, and original hypothesis. |
| Evidence and timeline quality | 20% | Reconstruct decisions and events with reliable, time-stamped evidence. |
| Root-cause depth | 20% | Identify system and process conditions rather than stopping at symptoms. |
| Customer and business impact | 15% | Quantify user harm, adoption loss, revenue impact, trust, and operational cost. |
| Corrective action ownership | 15% | Assign specific owners, deadlines, dependencies, and measurable actions. |
| Learning verification | 15% | Check whether actions changed the underlying condition and reduced recurrence. |

Weights total 100%. Factor scores represent evidence maturity in the example, not a universal benchmark.

## 7. Decision method

The assessment measures the quality of the postmortem process. The Python, JavaScript, and SQL examples also rank illustrative corrective actions using severity × likelihood × recurrence. This prioritizes investigation; it is not a statistically validated risk model.

The shared assessment validates unique non-empty factor names, positive finite weights, scores from 0 to 100, and evidence flags. Weighted score = SUM(score × weight) / SUM(weight). Scores below 60 are improvement gaps. Missing evidence or any score below 35 produces BLOCK. PROCEED requires a score of at least 80 and every factor at least 60. Otherwise the result is CONDITIONAL.

## 8. Implementation files

- day_117_product_failure_analysis.py: Python validation, weighted scoring, and topic-specific calculation.
- day_117_product_failure_analysis.js: JavaScript implementation with the same model.
- day_117_product_failure_analysis.cpp: C++17 fixed-array assessment.
- day_117_product_failure_analysis.java: Java 17 typed-record assessment.
- day_117_product_failure_analysis.sql: PostgreSQL data model, sample rows, summary view, and topic query.
- README.md: learning objectives, scenario, execution, and exercises.

No third-party packages are required.

## 9. Run the examples

```bash
python3 day_117_product_failure_analysis.py
node day_117_product_failure_analysis.js
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_117_product_failure_analysis.cpp -o assessment
./assessment
javac day_117_product_failure_analysis.java
java Day117ProductFailureAnalysis
psql -d product_management -f day_117_product_failure_analysis.sql
```

Inspect the SQL assessment with:

```sql
SELECT * FROM pm_day_117_assessment_summary;
```

## 10. Interpretation and edge cases

Review factor-level evidence, not only the total. Test missing evidence, duplicate names, non-finite numbers, boundary scores, invalid weights, and repeated SQL execution. For estimates and forecasts, vary one assumption at a time and record the sensitivity.

## 11. Product-management application

1. Blameless postmortem and evidence timeline
2. Root-cause and contributing-factor map
3. Corrective-action register with priority and owner
4. Verification plan and organizational learning record

For each action capture a clear owner, expected outcome, target date, dependency, data source, and verification method. Keep decisions and assumptions discoverable.

## 12. Limitations and responsible use

All sample scores, thresholds, and calculations are educational. They do not establish product-market fit, investment approval, compliance, or a guaranteed business outcome. Real decisions require validated data, context-specific criteria, scenario analysis, and stakeholder review.

## 13. Further practice

1. Replace sample scores with evidence from a real or carefully constructed case.
2. Explain and defend the factor weights.
3. Identify the most important assumption that could reverse the decision.
4. Produce a concise decision memo with options, evidence, trade-offs, owners, and review dates.

## 14. Expected outcome

A working cross-language example and a structured way to connect product failure analysis with measurable value, explicit assumptions, and accountable execution.
