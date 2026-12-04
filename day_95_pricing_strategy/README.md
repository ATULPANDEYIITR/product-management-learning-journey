# Pricing Strategy: Design, Evaluation and Governance

## 1. Pricing as a Business Decision

Pricing strategy determines how an organisation converts the value of a product or service into revenue. It influences customer acquisition, market positioning, contribution margin, customer retention and profitability.

A pricing decision requires more than calculating a selling price. It must consider:

- The cost of producing and delivering the product.
- The economic value perceived by customers.
- Competitor prices and market positioning.
- Customer willingness to pay.
- Billing frequency and consumption patterns.
- Customer acquisition and retention.
- Operational and financial constraints.
- Approval and publication requirements.

The six strategies implemented in this project address different commercial objectives. They are not interchangeable formulas.

## 2. Six Pricing Strategies

### 2.1 Cost-Plus Pricing

Cost-plus pricing determines the selling price by adding a percentage markup to the unit cost.

**Formula**

Selling Price = Unit Cost × (1 + Markup Percentage / 100)

For a product costing ₹450 with a 50% markup:

Selling Price = 450 × 1.50 = ₹675

Gross margin is calculated differently from markup.

Gross Margin Percentage = (Selling Price - Unit Cost) / Selling Price × 100

For the example:

Gross Margin = (675 - 450) / 675 × 100 = 33.33%

A 50% markup therefore does not represent a 50% gross margin.

**Commercial application**

- Manufacturing.
- Contract-based services.
- Professional services.
- Products with reasonably predictable production costs.

**Limitations**

Cost-plus pricing does not directly measure customer willingness to pay. A cost increase may produce a higher price even when customers do not perceive additional value.

### 2.2 Value-Based Pricing

Value-based pricing uses the economic value perceived by the customer rather than production cost as its principal reference.

**Formula**

Selling Price = Perceived Customer Value × Value Capture Percentage / 100

If a software product provides ₹5,000 of estimated customer value and the organisation captures 25%:

Selling Price = ₹5,000 × 0.25 = ₹1,250

The remaining ₹3,750 represents the value retained by the customer under this simplified model.

**Commercial application**

- Enterprise software.
- Cybersecurity platforms.
- Automation services.
- Business intelligence systems.
- Specialist professional services.

The principal challenge is estimating customer value accurately. Perceived value may differ between customer segments, industries and use cases.

The Python and Java implementations explicitly distinguish perceived value from unit cost.

### 2.3 Competitive Pricing

Competitive pricing uses market observations to establish a price relative to competing products.

The implementations calculate the median competitor price to reduce sensitivity to unusually high or low observations.

**Formula**

Selling Price = Competitor Median × (1 + Positioning Adjustment / 100)

For competitor prices of ₹999, ₹1,299, ₹1,499 and ₹1,799:

Median = (₹1,299 + ₹1,499) / 2 = ₹1,399

At a 5% discount:

Selling Price = ₹1,399 × 0.95 = ₹1,329.05

Positioning can be:

- Below the competitor benchmark.
- Equal to the benchmark.
- Above the benchmark.

Competitive pricing requires reliable market observations. Prices must be comparable in terms of product features, service levels, contract duration, taxes and billing conditions.

### 2.4 Freemium Pricing

Freemium combines a free service tier with one or more paid tiers.

The free tier reduces the initial adoption barrier. Paid tiers provide additional functionality, capacity or service levels.

The implementation models:

- Free-tier price.
- Free usage limit.
- Premium usage limit.
- Premium price.

For example:

| Feature | Free | Premium |
|---|---:|---:|
| Monthly processing units | 100 | 5,000 |
| Price | ₹0 | ₹999 |
| Priority support | No | Yes |
| Advanced reporting | Limited | Available |

Freemium is not simply a free trial. A free tier can remain available indefinitely, subject to its usage restrictions.

**Important business measures**

- Free-to-paid conversion rate.
- Cost of serving free users.
- Customer acquisition cost.
- Premium customer retention.
- Revenue per paying customer.
- Contribution margin.

The free tier must be economically sustainable. Unlimited free consumption can create substantial operating costs.

### 2.5 Subscription Pricing

Subscription pricing charges customers at recurring intervals for continued access to a product or service.

The implementation supports monthly and annual billing.

For a monthly price of ₹1,200 and a 15% annual discount:

Annual Price = ₹1,200 × 12 × 0.85

Annual Price = ₹12,240

The annual payment is lower than twelve separate monthly payments.

**Important measures**

| Metric | Meaning |
|---|---|
| MRR | Monthly recurring revenue |
| ARR | Annual recurring revenue |
| Churn | Rate at which customers discontinue |
| ARPU | Average revenue per user |
| LTV | Estimated lifetime customer value |
| CAC | Customer acquisition cost |

Subscription pricing is appropriate when customers receive continuous access, maintenance, updates or ongoing services.

The implementation treats the billing period and annual discount as separate parameters.

### 2.6 Usage-Based Pricing

Usage-based pricing charges customers according to measurable consumption.

Examples include:

- API requests.
- Cloud storage.
- Data processing.
- Network traffic.
- Transaction volume.
- Computing time.

The implementation supports included units and a minimum charge.

**Formula**

Billable Units = Maximum of (Total Units - Included Units, 0)

Usage Charge = Maximum of (Billable Units × Unit Rate, Minimum Charge)

Example:

| Parameter | Value |
|---|---:|
| Total units | 2,500 |
| Included units | 500 |
| Billable units | 2,000 |
| Price per unit | ₹0.80 |
| Minimum charge | ₹100 |
| Total charge | ₹1,600 |

Usage-based pricing requires accurate consumption measurement, clear billing periods and mechanisms for handling duplicate or delayed usage records.

## 3. Comparison of Pricing Strategies

| Strategy | Primary pricing reference | Main objective | Important risk |
|---|---|---|---|
| Cost-plus | Production cost | Recover cost and earn margin | Ignoring customer value |
| Value-based | Customer-perceived value | Capture economic value | Incorrect value estimation |
| Competitive | Competitor prices | Market positioning | Price competition |
| Freemium | Tier differentiation | Customer acquisition and conversion | Free-user servicing costs |
| Subscription | Recurring access | Predictable recurring revenue | Customer churn |
| Usage-based | Consumption | Monetise actual usage | Revenue variability |

A company may use several strategies across different products or customer segments. For example, an enterprise platform can have a subscription fee combined with usage-based charges for additional processing.

Such combinations require explicit billing rules to prevent double charging and inconsistent customer agreements.

## 4. Demand, Revenue and Profitability

A proposed price must be evaluated against expected demand and operating expenses.

The implementations use the following simplified model.

**Expected Customers**

Expected Customers = Potential Customers × Conversion Rate

**Revenue**

Revenue = Expected Customers × Selling Price

**Variable Expenses**

Variable Expenses = Expected Customers × Variable Cost per Customer

**Profit**

Profit = Revenue - Variable Expenses - Fixed Expenses

**Break-Even Customers**

Break-Even Customers = Fixed Expenses / Contribution per Customer

Contribution per Customer = Selling Price - Variable Cost per Customer

The break-even calculation is valid only when contribution per customer is positive.

For the example used in the source files:

| Parameter | Value |
|---|---:|
| Potential customers | 10,000 |
| Conversion rate | 8% |
| Expected customers | 800 |
| Selling price | ₹1,200 |
| Variable cost | ₹350 |
| Fixed expenses | ₹250,000 |
| Revenue | ₹960,000 |
| Variable expenses | ₹280,000 |
| Profit | ₹430,000 |
| Break-even customers | 295 |

This is a deterministic scenario model. It does not assume that demand remains constant when prices change.

A production pricing analysis should incorporate price elasticity, customer segmentation, competitive responses and uncertainty.

## 5. Implementation Architecture

The five source files provide different engineering perspectives on the same pricing domain.

| File | Main responsibility | Engineering perspective |
|---|---|---|
| Python | Pricing calculations and workflow simulation | Object-oriented business modelling |
| JavaScript | Asynchronous pricing evaluation and event publication | Event-driven application architecture |
| C++17 | Pricing validation and policy-controlled publication | Efficient governance engine |
| Java 17 | Enterprise pricing approvals and domain services | Strong domain modelling |
| PostgreSQL | Pricing, approvals, subscriptions and invoices | Relational data integrity |

### 5.1 Python Implementation

The Python script uses:

- `Enum` for strategy and billing classifications.
- `dataclass` for immutable product information.
- Classes for pricing calculations and catalog management.
- Dictionaries for pricing records.
- Exceptions for invalid financial inputs.
- `unittest` for executable validation.

`PricingEngine` implements all six strategies independently.

`DemandScenario` calculates revenue, expenses, profitability and break-even customers.

`PricingCatalog` stores the latest result for each product and strategy combination.

The test suite verifies representative calculations, validation failures and minimum usage charges.

The implementation uses only Python standard-library modules.

### 5.2 JavaScript Implementation

The JavaScript implementation models pricing as an asynchronous business workflow.

Its main components are:

| Component | Responsibility |
|---|---|
| Product | Validated product information |
| PricingPolicy | Strategy-specific price calculations |
| PricingEventBus | Publication of pricing events |
| PricingRepository | Storage of calculated results |
| PricingWorkflow | Evaluation and publication orchestration |
| DemandModel | Revenue and demand calculations |

The implementation uses:

- `Map` for indexed pricing records.
- `EventEmitter` for event-driven processing.
- `Promise` and `async/await` for asynchronous execution.
- Private class fields for repository encapsulation.
- `Object.freeze()` for immutable data.
- `crypto.randomUUID()` for event identifiers.

Two events are supported:

- `price.evaluated`
- `price.failed`

This distinction allows an application to separate successful pricing decisions from validation or policy failures.

The in-memory repository is suitable for demonstrating workflow behaviour. A production implementation requires durable storage and transaction management.

### 5.3 C++17 Implementation

The C++ program provides a pricing governance and validation engine.

Its domain model includes:

- `Product`.
- `PricingResult`.
- `PricingEngine`.
- `RepositoryPolicy`.
- `PricingRepository`.
- `DemandResult`.

The pricing engine produces structured results containing strategy-specific metrics.

`RepositoryPolicy` evaluates whether a calculated price satisfies minimum margin, value capture and competitive positioning restrictions.

A calculation can therefore be mathematically valid but rejected by repository policy.

The repository uses a `std::map` keyed by product identifier and strategy.

Lookup and insertion have logarithmic complexity in the number of stored records.

The implementation uses standard-library containers and algorithms without third-party dependencies.

### 5.4 Java 17 Implementation

The Java implementation emphasises enterprise governance and explicit domain types.

Its principal components are:

- `Product` record.
- `PricingResult` record.
- `PricingRules`.
- `Approval`.
- `ReviewPolicy`.
- `ApprovalService`.
- `GovernanceDecision`.
- `DemandService`.
- `PricingRegistry`.

The approval workflow separates price calculation from authorisation.

A pricing result must satisfy the applicable governance policy before publication.

Approval evaluation considers:

1. The number of eligible reviewers.
2. Whether reviewers have approved.
3. Whether independent approval is required.
4. Maximum permitted value capture.
5. Minimum permitted gross margin.

The implementation uses immutable records and collections to reduce unintended modification of business decisions.

The approval model is illustrative. Production systems should also enforce role-based access, reviewer conflict-of-interest rules, approval expiry and audit retention.

### 5.5 PostgreSQL Implementation

The database models a relational pricing-management system.

Its principal entities are:

| Table | Purpose |
|---|---|
| `products` | Product identity, cost and perceived value |
| `competitor_prices` | Market observations |
| `pricing_plans` | Commercial plan configuration |
| `pricing_calculations` | Historical calculation records |
| `users` | Reviewer identities |
| `pricing_approvals` | Approval decisions |
| `approval_policies` | Governance requirements |
| `customers` | Customer information |
| `subscriptions` | Recurring commercial agreements |
| `usage_records` | Consumption information |
| `invoices` | Billing records |
| `pricing_experiments` | Price experiment results |

The database uses foreign keys, unique constraints, check constraints, indexes, triggers and stored routines.

Historical pricing calculations are protected against modification through a trigger. New decisions are recorded as new calculations.

`calculate_price()` implements strategy-specific database calculations.

`evaluate_pricing_eligibility()` checks approval requirements and applicable financial restrictions.

`record_pricing_calculation()` creates a calculation record using the supplied strategy and parameters.

The reporting view combines calculation records with approval information.

The SQL also demonstrates:

- Competitor price aggregation.
- Median market price calculation.
- Approval reporting.
- Subscription usage billing.
- Break-even analysis.
- Price experiment comparisons.
- Transactional invoice processing.

The database script uses the `pricing` schema to isolate its objects.

## 6. Pricing Governance and Approval Controls

Pricing calculations and pricing authorisation are separate activities.

A calculated price does not automatically become an approved commercial price.

A governance process can be represented as:

Product and Cost Information
    |
    v
Market and Customer Value Analysis
    |
    v
Strategy Selection
    |
    v
Price Calculation
    |
    v
Financial Validation
    |
    v
Approval Review
    |
    v
Policy Eligibility
    |
    v
Publication
    |
    v
Customer Billing

Typical approval responsibilities include:

| Role | Responsibility |
|---|---|
| Product Manager | Product positioning and customer value |
| Finance Reviewer | Cost, margin and revenue assessment |
| Sales Manager | Commercial feasibility |
| Pricing Director | Strategic pricing authorisation |

The Python and C++ implementations concentrate on pricing evaluation and policy validation.

The Java implementation explicitly models reviewer eligibility and independent approval.

The PostgreSQL implementation stores approval decisions and evaluates them against configured policies.

## 7. Important Business and Technical Edge Cases

### Invalid Financial Inputs

Negative costs, invalid discounts, non-finite prices and incorrect usage quantities must be rejected.

The implementations validate financial inputs before calculating a price.

### Missing Competitor Information

Competitive pricing cannot be calculated reliably without competitor observations.

The implementations reject this condition rather than silently substituting an arbitrary price.

### Zero Contribution Margin

When variable cost equals or exceeds the selling price, the simplified break-even calculation cannot produce a valid finite customer requirement.

The demand models represent this condition explicitly.

### Zero-Price Freemium Tiers

The free tier has a zero price, but the premium tier must have a positive price.

The premium usage limit must exceed the free usage limit.

### Annual Subscription Discounts

Annual discounts must remain below 100%.

The calculation distinguishes the annual amount from its monthly equivalent.

### Usage Below Included Allowance

When usage does not exceed included units, billable usage is zero. A minimum charge may still apply.

### Inactive Reviewers

An inactive reviewer must not provide an eligible approval.

The database validates reviewer activity when an approval is recorded.

### Duplicate Records

Unique constraints prevent duplicate competitor observations for the same timestamp, duplicate customer email addresses and duplicate subscription billing periods.

## 8. Security and Production Considerations

A production pricing system handles commercially sensitive information.

Important controls include:

- Role-based access to pricing calculations and approval operations.
- Authentication of customers and internal reviewers.
- Encryption of data in transit and at rest.
- Parameterised database queries.
- Audit trails for price changes and approval decisions.
- Protection against unauthorised modification of historical records.
- Validation of currency and financial precision.
- Restricted access to competitor information.
- Explicit billing-period and time-zone definitions.
- Idempotent invoice processing.
- Reconciliation between consumption records and invoices.
- Monitoring of abnormal pricing changes.
- Versioned pricing policies.

Financial values should use decimal arithmetic or fixed-precision database types. Binary floating-point calculations can produce rounding differences.

The Python, JavaScript, C++ and Java examples use floating-point values for compact demonstration purposes. Their financial calculations should use decimal arithmetic or integer minor currency units when adapted for actual billing.

The PostgreSQL implementation uses `NUMERIC` for monetary values.

The sample database uses illustrative data and does not implement a complete payment gateway, tax calculation engine, refund workflow or multi-currency exchange mechanism.

## 9. Performance and Scalability

Pricing calculations are generally inexpensive, but the surrounding commercial workflow can become data-intensive.

| Operation | Expected complexity |
|---|---|
| Cost-plus calculation | O(1) |
| Value-based calculation | O(1) |
| Competitor median after sorting | O(n log n) |
| Indexed pricing lookup | O(log n) for ordered maps |
| Hash-based repository lookup | Expected O(1) |
| Usage aggregation | Depends on indexed record volume |
| Approval evaluation | O(r), where r is the number of review records |

For large systems:

- Index product and strategy identifiers.
- Partition historical usage data by billing period when appropriate.
- Retain historical pricing calculations separately from current plan configuration.
- Cache frequently accessed published prices.
- Process large usage batches asynchronously.
- Use transaction boundaries for invoice creation.
- Prevent duplicate billing through idempotency keys and unique constraints.
- Monitor query plans and database execution times.

## 10. Execution

The source files use the following runtime environments:

| Implementation | Runtime |
|---|---|
| Python | Python 3.10 or later |
| JavaScript | Node.js 18 or later |
| C++ | C++17-compatible compiler |
| Java | Java 17 |
| PostgreSQL | PostgreSQL 15 or later |

The Python script executes its pricing scenarios and validation tests.

The JavaScript file runs its event-driven workflow through Node.js.

The C++ program can be compiled using a C++17 compiler.

The Java source uses the `PricingGovernance` public class and can be compiled and executed using Java 17.

The PostgreSQL script creates the schema, tables, functions, procedures, triggers, sample records, reports and invoice-processing demonstration within a transaction.

The PostgreSQL script is intended for a fresh or compatible database installation. Existing objects with conflicting definitions may require migration or schema-version management.

## 11. Technical Learning Outcomes

The implementations demonstrate the relationship between commercial strategy, financial calculations, application architecture, governance and persistent data management.

The key distinctions are:

- Cost-plus pricing starts from cost.
- Value-based pricing starts from customer-perceived value.
- Competitive pricing starts from market observations.
- Freemium pricing separates free and paid service levels.
- Subscription pricing charges for recurring access.
- Usage-based pricing charges for measured consumption.

A technically correct pricing formula is only one part of a commercial pricing system. A reliable implementation must also validate assumptions, evaluate demand, maintain pricing history, apply approval policies, protect financial records and produce accurate customer invoices.
