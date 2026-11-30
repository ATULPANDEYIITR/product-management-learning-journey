# Statistical Thinking: Statistical Analysis and Decision Engineering

## 1. Introduction

Statistical thinking is the systematic use of data, probability, uncertainty, and quantitative reasoning to understand phenomena and support decisions.

It involves more than calculating averages. A complete statistical analysis examines:

- The characteristics of observed data.
- The variation between observations.
- The probability of possible outcomes.
- The uncertainty associated with estimated parameters.
- Relationships between variables.
- The reliability and limitations of statistical conclusions.

This project implements these concepts through five independent technical implementations in Python, JavaScript, C++17, Java 17, and PostgreSQL.

The central analytical scenario concerns business transaction values and their relationship with advertising expenditure.

## 2. Statistical Data Model

The analytical workflow begins with observations.

An observation represents a recorded measurement of a variable. A dataset contains multiple observations collected under a defined analytical process.

Example:

| Observation | Advertising expenditure | Transaction value |
|---|---:|---:|
| 1 | 10 | 120 |
| 2 | 12 | 135 |
| 3 | 13 | 142 |
| 4 | 11 | 128 |
| 5 | 14 | 150 |
| 6 | 16 | 165 |

Two variables are represented:

- Advertising expenditure: explanatory variable.
- Transaction value: response variable.

The dataset contains paired observations. Pairing is essential when calculating covariance and correlation because each advertising measurement must correspond to the correct transaction measurement.

The analytical structure is:

Dataset → Observations → Descriptive Analysis → Probability Analysis → Statistical Inference → Relationship Analysis → Decision Support

## 3. Measures of Central Tendency

Central tendency describes the typical or central position of observations.

### 3.1 Arithmetic Mean

The arithmetic mean is the sum of observations divided by the number of observations.

\[
\bar{x}=\frac{1}{n}\sum_{i=1}^{n}x_i
\]

Where:

- \(x_i\) represents an observation.
- \(n\) represents the number of observations.
- \(\bar{x}\) represents the arithmetic mean.

For observations 10, 20, 30, 40, and 50:

\[
\bar{x}=\frac{10+20+30+40+50}{5}=30
\]

The mean incorporates every observation. Consequently, unusually large or small values can influence it substantially.

### 3.2 Median

The median is the middle observation after sorting the dataset.

For an odd number of observations:

\[
Median=x_{\left(\frac{n+1}{2}\right)}
\]

For an even number of observations:

\[
Median=
\frac{x_{(n/2)}+x_{(n/2+1)}}{2}
\]

The median is less sensitive to extreme observations than the mean.

It is useful for:

- Income analysis.
- Property prices.
- Transaction values with extreme observations.
- Skewed business distributions.

### 3.3 Mode

The mode is the most frequently occurring value.

A dataset can have:

- One mode.
- Multiple modes.
- No unique mode.

The implementations return no unique mode when multiple values share the highest frequency.

### 3.4 Comparison

| Measure | Main characteristic | Sensitivity to outliers |
|---|---|---|
| Mean | Arithmetic average | High |
| Median | Central ordered observation | Low |
| Mode | Most frequent observation | Depends on frequency pattern |

The appropriate measure depends on the distribution and analytical objective.

## 4. Measures of Dispersion

Dispersion measures how widely observations are distributed around their central position.

### 4.1 Range

The range is the difference between the largest and smallest observations.

\[
Range=X_{\max}-X_{\min}
\]

It is straightforward to calculate but depends entirely on two observations.

### 4.2 Population Variance

Population variance measures the average squared deviation from the population mean.

\[
\sigma^2=
\frac{\sum_{i=1}^{N}(x_i-\mu)^2}{N}
\]

Here, \(N\) represents the complete population.

### 4.3 Sample Variance

Sample variance estimates population variance from a sample.

\[
s^2=
\frac{\sum_{i=1}^{n}(x_i-\bar{x})^2}{n-1}
\]

The denominator \(n-1\) is Bessel's correction.

It compensates for the loss of one degree of freedom when the sample mean is estimated from the same observations.

Population variance and sample variance are not interchangeable.

| Characteristic | Population variance | Sample variance |
|---|---|---|
| Denominator | N | n - 1 |
| Purpose | Describe complete population | Estimate population variability |
| Symbol | \(\sigma^2\) | \(s^2\) |

### 4.4 Standard Deviation

Standard deviation is the square root of variance.

\[
\sigma=\sqrt{\sigma^2}
\]

\[
s=\sqrt{s^2}
\]

It expresses variability in the original measurement unit.

For transaction values measured in monetary units, standard deviation is also expressed in monetary units.

### 4.5 Interquartile Range

The interquartile range measures the spread of the middle 50% of observations.

\[
IQR=Q_3-Q_1
\]

Where:

- \(Q_1\) is the first quartile.
- \(Q_3\) is the third quartile.

The IQR is less affected by extreme observations than the range.

### 4.6 Coefficient of Variation

The coefficient of variation measures relative variability.

\[
CV=\frac{\sigma}{|\mu|}\times100
\]

It allows comparison of variability across datasets measured on different scales, provided the measurement scale has a meaningful zero and the mean is nonzero.

A coefficient of variation should not be interpreted mechanically when the mean is close to zero or when the variable is not meaningfully ratio-scaled.

## 5. Quantiles and Distribution Position

Quantiles divide an ordered dataset into specified proportions.

| Quantile | Interpretation |
|---|---|
| 10th percentile | 10% of observations are at or below this value |
| 25th percentile | First quartile |
| 50th percentile | Median |
| 75th percentile | Third quartile |
| 90th percentile | 90% of observations are at or below this value |

The implementations use linear interpolation between adjacent ordered observations.

For a sorted dataset, the interpolation position is:

\[
h=(n-1)p
\]

Where \(p\) represents the desired probability.

This method provides consistent quantile calculations across the implementations.

Different statistical packages may use different quantile conventions. Results should therefore be compared using the same convention.

## 6. Probability Distributions

A probability distribution describes the possible values of a random variable and their associated probabilities.

Distributions are fundamental to statistical inference because they provide mathematical models for uncertainty.

### 6.1 Normal Distribution

The normal distribution is a continuous, symmetric, bell-shaped probability distribution.

Its parameters are:

- Mean \(\mu\).
- Standard deviation \(\sigma\).

Its probability density function is:

\[
f(x)=
\frac{1}{\sigma\sqrt{2\pi}}
e^{-\frac{(x-\mu)^2}{2\sigma^2}}
\]

Important properties:

- Mean equals median equals mode.
- The distribution is symmetric around its mean.
- Total probability equals one.
- The standard deviation controls dispersion.

The empirical 68-95-99.7 rule states that approximately:

| Interval | Approximate probability |
|---|---:|
| Mean ± 1 standard deviation | 68% |
| Mean ± 2 standard deviations | 95% |
| Mean ± 3 standard deviations | 99.7% |

These are approximations, not universal rules for arbitrary datasets.

### 6.2 Standard Normal Distribution

A standard normal distribution has:

\[
\mu=0,\quad \sigma=1
\]

The standardization formula is:

\[
Z=\frac{X-\mu}{\sigma}
\]

A Z-score indicates how many standard deviations an observation is above or below the mean.

Positive Z-scores indicate observations above the mean. Negative Z-scores indicate observations below it.

### 6.3 Uniform Distribution

A continuous uniform distribution assigns constant probability density throughout an interval.

For \(a\leq x\leq b\):

\[
f(x)=\frac{1}{b-a}
\]

Its mean and variance are:

\[
E(X)=\frac{a+b}{2}
\]

\[
Var(X)=\frac{(b-a)^2}{12}
\]

### 6.4 Bernoulli Distribution

The Bernoulli distribution models an experiment with two possible outcomes.

\[
X\in\{0,1\}
\]

Its parameter \(p\) represents the probability of success.

\[
P(X=1)=p
\]

\[
P(X=0)=1-p
\]

\[
E(X)=p
\]

\[
Var(X)=p(1-p)
\]

Applications include binary transaction outcomes and success/failure experiments.

### 6.5 Exponential Distribution

The exponential distribution models nonnegative waiting times in appropriate stochastic processes.

Its probability density function is:

\[
f(x)=\lambda e^{-\lambda x},\quad x\geq0
\]

Its expected value and variance are:

\[
E(X)=\frac{1}{\lambda}
\]

\[
Var(X)=\frac{1}{\lambda^2}
\]

The parameter \(\lambda\) is the rate.

The exponential distribution has the memoryless property.

## 7. Probability Density and Cumulative Probability

Probability density and cumulative probability represent different concepts.

The probability density function describes relative density at a point.

The cumulative distribution function gives the probability that a random variable is less than or equal to a specified value.

\[
F(x)=P(X\leq x)
\]

For continuous random variables:

\[
P(a\leq X\leq b)=F(b)-F(a)
\]

The Python, JavaScript, C++, and PostgreSQL implementations provide normal density and cumulative probability calculations.

A density value is not itself the probability of observing an exact continuous value.

## 8. Confidence Intervals

A confidence interval estimates a population parameter using sample information.

For a sample mean with known population standard deviation:

\[
CI=
\bar{x}\pm z_{\alpha/2}
\frac{\sigma}{\sqrt{n}}
\]

Where:

- \(\bar{x}\) is the sample mean.
- \(\sigma\) is the known population standard deviation.
- \(n\) is the sample size.
- \(z_{\alpha/2}\) is the normal critical value.

When population standard deviation is unknown, a Student's t distribution is generally appropriate:

\[
CI=
\bar{x}\pm t_{\alpha/2,n-1}
\frac{s}{\sqrt{n}}
\]

The distinction is important.

### 8.1 Confidence-Level Interpretation

A 95% confidence procedure produces intervals that contain the true population parameter in approximately 95% of repeated samples, under the assumptions of the procedure.

It does not mean that 95% of observations lie inside the calculated interval.

It also does not mean that the fixed population parameter has a 95% probability of changing its position.

### 8.2 Normal Approximation

The implementations calculate confidence intervals using predefined normal critical values.

The sample-standard-deviation version is a normal approximation. It is not an exact Student's t interval.

This distinction matters particularly for small samples.

### 8.3 Bootstrap Confidence Intervals

Bootstrap resampling estimates sampling uncertainty by repeatedly sampling observations with replacement.

Procedure:

1. Start with the observed sample.
2. Randomly select observations with replacement.
3. Preserve the original sample size.
4. Calculate the statistic for the resampled dataset.
5. Repeat the process.
6. Sort the resulting estimates.
7. Extract the required percentile bounds.

For a percentile bootstrap interval:

\[
CI=
[Q_{\alpha/2},Q_{1-\alpha/2}]
\]

Bootstrap intervals can be useful when theoretical standard-error calculations are difficult.

Their reliability still depends on the representativeness of the original sample and the appropriateness of the resampling method.

The implementations use fixed random seeds in their examples to support reproducibility.

## 9. Covariance and Correlation

Covariance and correlation describe relationships between two variables.

### 9.1 Covariance

Sample covariance is calculated as:

\[
Cov(X,Y)=
\frac{\sum_{i=1}^{n}(x_i-\bar{x})(y_i-\bar{y})}
{n-1}
\]

Interpretation:

- Positive covariance: variables tend to move together.
- Negative covariance: variables tend to move in opposite directions.
- Zero covariance: no linear covariance is observed.

Covariance is affected by the measurement scales of both variables.

### 9.2 Pearson Correlation

Pearson's correlation coefficient measures the strength and direction of a linear relationship.

\[
r=
\frac{
\sum(x_i-\bar{x})(y_i-\bar{y})
}{
\sqrt{
\sum(x_i-\bar{x})^2
\sum(y_i-\bar{y})^2
}
}
\]

Its value lies between -1 and +1.

| Coefficient | Interpretation |
|---|---|
| +1 | Perfect positive linear relationship |
| 0 | No linear correlation |
| -1 | Perfect negative linear relationship |

A practical descriptive classification is:

| Absolute correlation | Descriptive strength |
|---|---|
| Below 0.20 | Negligible |
| 0.20 to below 0.40 | Weak |
| 0.40 to below 0.60 | Moderate |
| 0.60 to below 0.80 | Strong |
| 0.80 to 1.00 | Very strong |

These boundaries are conventions, not universal statistical laws.

### 9.3 Spearman Rank Correlation

Spearman correlation evaluates monotonic relationships using ranked observations.

It is based on Pearson correlation applied to ranks.

The implementation uses average ranks for tied observations.

It is useful when:

- Relationships are monotonic but not linear.
- Variables are ordinal.
- Extreme numerical values make rank-based analysis preferable.

### 9.4 Correlation Is Not Causation

A positive correlation between advertising expenditure and transaction value does not prove that advertising expenditure causes increased transactions.

Other variables may influence both measurements.

Potential confounding variables include:

- Seasonal demand.
- Product pricing.
- Customer demographics.
- Marketing channel.
- Market conditions.
- Promotional campaigns.

Causal conclusions require an appropriate research design and additional analytical assumptions.

## 10. Outlier Detection

An outlier is an observation that differs substantially from the overall pattern of a dataset.

The implementations use the interquartile-range rule.

Lower boundary:

\[
L=Q_1-1.5(IQR)
\]

Upper boundary:

\[
U=Q_3+1.5(IQR)
\]

Observations outside these boundaries are flagged.

Outliers should not automatically be deleted.

They may represent:

- Data-entry errors.
- Measurement errors.
- Rare but legitimate events.
- Exceptional business activity.
- Important operational failures.

An outlier should be investigated before any exclusion decision.

## 11. Implementation Architecture

Each language provides an independent implementation of the same statistical domain.

### 11.1 Python

Python provides the primary statistical analysis workflow.

| Component | Responsibility |
|---|---|
| StatisticalAnalyzer | Descriptive and inferential calculations |
| DistributionSimulator | Random distribution generation |
| DescriptiveStatistics | Structured analytical results |
| ConfidenceInterval | Confidence interval representation |
| CorrelationResult | Relationship measurements |
| StatisticalError | Statistical exception handling |

Python-specific implementation decisions:

- Dataclasses provide structured immutable result objects.
- Enums identify supported probability distributions.
- `statistics` supplies established standard-library calculations.
- `math` implements probability density and cumulative probability.
- `random.Random` provides reproducible simulation.
- Assertions verify important mathematical properties.
- JSON serialization supports analytical reporting.

The bootstrap implementation uses sampling with replacement and percentile extraction.

The report exporter uses exclusive file creation to avoid silently overwriting an existing report.

### 11.2 JavaScript

JavaScript provides an event-driven analytical monitoring model.

| Component | Responsibility |
|---|---|
| StatisticalMonitor | Observation collection |
| StatisticalPolicyEngine | Statistical decision evaluation |
| DistributionSimulator | Distribution generation |
| RandomGenerator | Reproducible pseudo-random values |
| StatisticalAnalysis functions | Statistical calculations |

JavaScript-specific engineering decisions:

- `Map` manages observation frequencies.
- `EventEmitter` publishes observation events.
- Promises and asynchronous file operations support report persistence.
- Frozen result objects reduce accidental modification.
- A bounded observation buffer controls memory growth.
- Compensated summation reduces floating-point accumulation error.

The monitor emits events when the running mean exceeds a configured threshold.

The policy engine evaluates sample size, variability, confidence interval availability, and outlier counts.

### 11.3 C++17

C++17 provides a computationally oriented implementation.

| Component | Responsibility |
|---|---|
| StatisticalEngine | Core statistical algorithms |
| DistributionSimulator | Random sample generation |
| StatisticalReport | Analytical output |
| DescriptiveStatistics | Statistical result structure |
| CorrelationResult | Correlation representation |

C++ implementation decisions:

- STL vectors represent observation collections.
- STL algorithms perform sorting, aggregation, and filtering.
- Structures model analytical results.
- Enums represent distribution types.
- Exceptions enforce validation.
- `mt19937` provides deterministic random-number generation.
- `normal_distribution`, `uniform_real_distribution`, and other standard distributions support simulation.

The implementation avoids third-party libraries.

It is suitable for understanding statistical computation and the relationship between algorithmic complexity and data processing.

### 11.4 Java 17

Java provides an enterprise-oriented statistical analysis service.

| Component | Responsibility |
|---|---|
| StatisticalService | Statistical calculations |
| AnalysisService | Analysis workflow coordination |
| AnalysisPolicy | Policy interface |
| VariabilityPolicy | Risk classification |
| DistributionSimulator | Probability distribution simulation |
| AnalysisRequest | Validated analysis request |
| AnalysisResult | Immutable analytical result |

Java-specific implementation decisions:

- Records represent immutable domain objects.
- Interfaces separate statistical policy from analytical execution.
- Enums define controlled statistical categories.
- Collections represent observations and analytical results.
- Streams support filtering and aggregation.
- Custom exceptions distinguish validation failures from insufficient data.
- Constructor validation protects domain objects.

The policy implementation classifies variability into low, moderate, high, and critical categories.

This demonstrates how statistical calculations can be integrated into an enterprise decision workflow.

### 11.5 PostgreSQL

PostgreSQL provides a relational statistical analysis environment.

| Database object | Responsibility |
|---|---|
| datasets | Dataset ownership and lifecycle |
| observations | Individual measurements |
| distributions | Distribution configuration |
| analysis_results | Statistical analysis results |
| correlation_results | Correlation measurements |
| dataset_audit | Status-change history |
| dataset_summary | Descriptive aggregation |
| outlier_report | Outlier identification |

Database-specific mechanisms:

- Identity columns generate primary keys.
- Foreign keys maintain dataset relationships.
- Check constraints enforce numeric and structural validity.
- JSONB stores additional observation metadata.
- GIN indexes support metadata queries.
- B-tree indexes support dataset and variable retrieval.
- Aggregate functions calculate mean, variance, and standard deviation.
- Ordered-set aggregates calculate quantiles.
- `CORR` calculates Pearson correlation.
- `COVAR_SAMP` calculates sample covariance.
- PL/pgSQL functions implement reusable statistical operations.
- Procedures enforce dataset validation.
- Triggers maintain audit history.
- Transactions protect grouped database operations.

The SQL implementation uses database-native calculations rather than transferring observations to an external application.

## 12. Statistical Database Workflow

The PostgreSQL workflow follows this sequence:

Dataset Registration
        |
        v
Observation Ingestion
        |
        v
Data Validation
        |
        v
Dataset Status Update
        |
        v
Descriptive Statistics
        |
        v
Distribution Analysis
        |
        v
Confidence Interval
        |
        v
Correlation Analysis
        |
        v
Outlier Reporting
        |
        v
Decision Reporting

The dataset status values are:

| Status | Meaning |
|---|---|
| DRAFT | Dataset is being prepared |
| VALIDATED | Basic validation has succeeded |
| ANALYZED | Reserved for completed analysis workflows |
| REJECTED | Dataset failed validation |

The audit trigger records status transitions.

The validation procedure checks the required sample size and observation integrity.

The transaction ensures that grouped successful operations can be committed together.

## 13. Statistical Assumptions and Limitations

Statistical results are meaningful only when their assumptions are considered.

### 13.1 Sampling

A sample should represent the population being studied.

Convenience samples and selection bias can produce misleading conclusions.

A large sample does not automatically eliminate systematic bias.

### 13.2 Independence

Many statistical methods assume independent observations.

Repeated observations from the same customer, organization, or time period may violate this assumption.

### 13.3 Distributional Assumptions

Normal-based confidence intervals rely on appropriate normality or sampling-distribution assumptions.

Small samples from strongly skewed populations require additional care.

### 13.4 Missing Data

The example implementations require complete numerical observations.

Missing values must be investigated and handled through an explicitly defined policy.

Silently replacing missing observations with zero can introduce serious bias.

### 13.5 Measurement Quality

Statistical precision does not guarantee measurement accuracy.

Incorrect data collection, inconsistent units, duplicate observations, and recording errors can invalidate otherwise correct calculations.

### 13.6 Multiple Comparisons

Repeated hypothesis tests increase the probability of false-positive findings.

When many statistical hypotheses are evaluated, appropriate multiple-testing procedures may be necessary.

### 13.7 Correlation Limitations

Pearson correlation measures linear association.

A low Pearson coefficient does not establish the absence of every possible relationship.

A high coefficient does not establish causation.

## 14. Computational Complexity

The principal algorithms have the following approximate time complexities.

| Operation | Time complexity |
|---|---|
| Mean | O(n) |
| Median | O(n log n) |
| Quantile | O(n log n) |
| Variance | O(n) |
| Standard deviation | O(n) |
| Covariance | O(n) |
| Pearson correlation | O(n) |
| Spearman correlation | O(n log n) |
| IQR outlier detection | O(n log n) |
| Normal density | O(1) |
| Normal cumulative probability | O(1) |
| Bootstrap mean interval | O(Bn) |

Where:

- \(n\) represents the sample size.
- \(B\) represents the number of bootstrap repetitions.

The bootstrap procedure can become computationally expensive for large datasets and high repetition counts.

For large-scale analytics, streaming algorithms, optimized numerical libraries, database aggregation, and parallel processing may be appropriate.

## 15. Reproducibility and Security

Reproducible statistical analysis requires consistent input data, calculation methods, and random-number generation.

The implementations use fixed seeds for their demonstration simulations.

Important operational controls include:

- Validate all numeric observations.
- Reject NaN and infinite values.
- Validate sample sizes.
- Verify paired observations before correlation.
- Record distribution parameters.
- Preserve the original observations.
- Record the analytical method.
- Protect generated reports.
- Use parameterized database operations.
- Restrict access to sensitive datasets.
- Maintain audit records.
- Avoid exposing confidential observations through application logs.

A random seed improves reproducibility but does not guarantee identical output across every programming language or random-number generator implementation.

## 16. Running the Implementations

### Python

Requirements:

- Python 3.10 or later.
- No external packages.

Run:

`python statistical_thinking.py`

The program performs descriptive analysis, probability calculations, confidence interval estimation, bootstrap resampling, outlier detection, distribution simulation, and validation tests.

It creates `statistical_report.json` when that filename does not already exist.

### JavaScript

Requirements:

- Node.js 18 or later.
- No external npm packages.

Run:

`node statistical_thinking.js`

The program executes statistical calculations, event-driven monitoring, policy evaluation, and JSON report generation.

### C++17

Compile:

`g++ -std=c++17 -O2 -Wall -Wextra -pedantic statistical_thinking.cpp -o statistical_thinking`

Run:

`./statistical_thinking`

The implementation uses only the C++ standard library.

### Java 17

Compile:

`javac StatisticalThinking.java`

Run:

`java StatisticalThinking`

The implementation uses Java 17 records and standard-library features.

### PostgreSQL

Execute the SQL file using a PostgreSQL 14 or later database.

The script creates the `statistical_lab` schema, domain types, relational tables, constraints, indexes, functions, views, procedures, triggers, sample observations, and analytical queries.

The database user must have permission to create schemas, tables, functions, procedures, and triggers.

## 17. Verification Scenarios

The implementations include validation cases covering important mathematical and computational properties.

| Test | Expected result |
|---|---|
| Mean of 1, 2, 3, 4, 5 | 3 |
| Median of 1, 2, 3, 4, 5 | 3 |
| Population variance of 1, 2, 3, 4, 5 | 2 |
| Pearson correlation of perfectly proportional variables | +1 |
| Spearman correlation of perfectly reversed ranks | -1 |
| Correlation with a constant variable | Rejected |
| Non-finite numerical observation | Rejected |
| Insufficient observations | Rejected |
| Invalid confidence level | Rejected |
| Invalid distribution parameters | Rejected |
| Extreme observations | Evaluated by the IQR rule |

## 18. Statistical Thinking in Practical Research

Statistical thinking is useful in multiple disciplines.

| Domain | Application |
|---|---|
| Business analytics | Revenue and transaction variability |
| Finance | Investment returns and portfolio risk |
| Economics | Relationships between economic indicators |
| Healthcare research | Clinical outcome distributions |
| Cybersecurity | Network traffic anomalies |
| Machine learning | Feature distributions and relationships |
| Operations research | Process variation and performance |
| Social sciences | Survey analysis and population inference |
| Quality engineering | Process monitoring and defect analysis |

The central analytical distinction is between describing observed data and making inferences about a wider population.

Descriptive statistics characterize the available observations. Probability models describe uncertainty. Confidence intervals quantify estimation uncertainty under stated assumptions. Correlation measures statistical association.

These mechanisms provide a structured foundation for evidence-based quantitative decisions.
