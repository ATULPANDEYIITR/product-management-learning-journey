# Product-Led Growth Management System

## 1. Product-Led Growth

Product-Led Growth (PLG) is a business strategy in which the product itself drives customer acquisition, activation, conversion, retention, and revenue expansion.

Rather than depending entirely on sales representatives to demonstrate value and close customers, a PLG business enables users to discover, experience, adopt, and purchase the product through self-service interactions.

The product generates measurable behavioral information at each stage of the customer lifecycle.

The implementations in this repository model five connected business mechanisms:

- Free trials and freemium acquisition.
- User onboarding and activation.
- Self-service adoption and conversion.
- Product usage and account expansion.
- Retention, referrals, and revenue measurement.

## 2. Product-Led Growth Lifecycle

The principal lifecycle is:

Acquisition
→ Signup
→ Onboarding
→ Activation
→ Engagement
→ Conversion
→ Retention
→ Expansion
→ Advocacy

Each stage has a distinct business purpose.

| Stage | Business objective | Measurement |
|---|---|---|
| Acquisition | Attract potential users | Signups |
| Signup | Register new users | Registration rate |
| Onboarding | Introduce product capabilities | Completion rate |
| Activation | Deliver initial product value | Activation rate |
| Engagement | Encourage repeated usage | Active users |
| Conversion | Generate paying customers | Conversion rate |
| Retention | Maintain customer relationships | Retention rate |
| Expansion | Increase account revenue | Expansion MRR |
| Advocacy | Generate referrals | Referral rate |

A customer does not automatically progress through every stage. Users may abandon onboarding, remain on a free plan, convert to paid subscriptions, or cancel.

The system therefore records lifecycle events rather than assuming that registration represents successful adoption.

## 3. Freemium Business Model

Freemium provides a permanently available free product tier with restricted functionality.

Users can continue using the product without purchasing a subscription.

The commercial objective is to demonstrate sufficient value that some users voluntarily upgrade to a paid offering.

### Implementation

The four implementations use the following subscription structure:

| Plan | Monthly price | Feature limit |
|---|---:|---:|
| Free | $0 | 3 |
| Trial | $0 | 20 |
| Pro | $49 | 100 |
| Business | $199 | 1,000 |

The feature limit represents a simplified entitlement model.

Actual commercial systems may apply restrictions to storage, API requests, collaborators, projects, exports, or advanced functionality.

### Freemium mechanics

1. A user registers without entering a paid subscription.
2. The application creates a free account.
3. The user accesses the features included in the free entitlement.
4. Product usage is recorded.
5. The application identifies activation and usage milestones.
6. The user can purchase a paid plan through a self-service workflow.

A freemium account does not automatically expire.

This distinguishes freemium from a time-limited free trial.

## 4. Free Trial Management

A free trial provides temporary access to paid product capabilities.

The implementation uses a 14-day trial.

The trial lifecycle is:

Trial Signup
→ Trial Activation
→ Product Usage
→ Trial Conversion or Expiration

Two outcomes are possible:

- Conversion: The user purchases a paid subscription.
- Expiration: Trial access ends and the account returns to the free tier.

The implementations represent trial states explicitly.

| State | Meaning |
|---|---|
| NONE | No active subscription |
| TRIALING | Temporary trial access |
| ACTIVE | Paid subscription |
| EXPIRED | Trial period ended |
| CANCELLED | Paid subscription cancelled |

Trial expiration must be evaluated against the actual expiration timestamp.

A scheduled background process can identify expired trials and update their subscription states.

The expiration process should be idempotent so that repeated scheduled executions do not generate duplicate business transitions.

## 5. Activation and Onboarding

Onboarding introduces the product and helps users perform the actions required to experience its value.

Activation occurs when a user reaches a defined product-value milestone.

Registration and activation are different events.

A registered user may never complete onboarding. An activated user has demonstrated meaningful product usage.

### Activation model

The implementations use three core activation events:

| Event | Description |
|---|---|
| project_created | User creates the first project |
| report_generated | User generates the first report |
| collaborator_invited | User invites the first collaborator |

The activation condition is:

All three core events must be completed.

The activation algorithm maintains a set of completed milestones.

When the set contains all required activation events, the user receives an activation timestamp and an activation event is recorded.

This approach avoids treating every product interaction as activation.

### Activation measurement

Activation rate is:

Activation Rate = (Activated Users / Total Signups) × 100

A business may define activation differently depending on its product.

For a collaboration platform, activation might require inviting colleagues and completing a shared project.

For an analytics platform, activation might require connecting a data source and generating the first report.

The activation definition should represent meaningful customer value rather than superficial activity.

## 6. Self-Service Product Adoption

Self-service adoption allows customers to discover and use product functionality without requiring direct assistance from a sales representative.

The implementations represent self-service through:

- Account registration.
- Guided onboarding.
- Feature access.
- Usage tracking.
- Subscription selection.
- Upgrade operations.
- Collaborator invitations.

The entitlement system determines whether a feature is available under a user's subscription plan.

The feature-access decision is based on the user's current plan and its associated restrictions.

A production implementation should perform entitlement checks on the server. Hiding a user-interface control is not sufficient security enforcement.

## 7. Product Analytics and Event Tracking

Product analytics captures interactions that reveal how customers use the product.

An event is a recorded occurrence associated with a user, timestamp, event type, and optional properties.

Examples include:

| Event | Business meaning |
|---|---|
| signup | Account registration |
| onboarding_completed | Setup completion |
| feature_used | Product interaction |
| activation | Core value achieved |
| trial_started | Trial acquisition |
| upgrade | Paid conversion |
| expansion | Account growth |
| cancellation | Customer churn |
| referral | Referral acquisition |

### Event-driven architecture

The JavaScript implementation uses Node.js EventEmitter.

The publisher emits growth events, and analytics listeners process them.

The event structure contains:

- Unique event identifier.
- User identifier.
- Event type.
- Event timestamp.
- Structured properties.

The Python implementation stores events using dataclasses.

The C++ implementation uses structured records and STL containers.

The Java implementation uses immutable records and an event publisher.

PostgreSQL stores events in a relational table with JSONB properties.

### Event-processing considerations

A production analytics pipeline should address:

- Duplicate event delivery.
- Out-of-order events.
- Missing event properties.
- Timezone consistency.
- Event retention.
- Privacy and consent.
- High-volume ingestion.
- Event schema changes.

The PostgreSQL implementation uses an optional idempotency key to support retry-safe event insertion.

## 8. Conversion and Monetization

Conversion occurs when a free or trial user becomes a paying customer.

The implementations require the account to achieve activation before the modeled self-service upgrade is accepted.

This is an illustrative commercial policy, not a universal requirement for every PLG business.

### Conversion workflow

1. The user creates an account.
2. The user completes onboarding.
3. The user reaches the activation milestone.
4. The user selects a paid plan.
5. The system validates eligibility.
6. The subscription changes to ACTIVE.
7. Monthly recurring revenue is updated.
8. The upgrade event is recorded.

### Conversion rate

Conversion Rate = (Paying Users / Total Signups) × 100

Trial Conversion Rate = (Trial Users Who Convert / Total Trial Users) × 100

The two metrics answer different questions.

The first measures monetization across the entire acquisition base.

The second measures the effectiveness of the free-trial acquisition model.

## 9. Revenue Metrics

### Monthly Recurring Revenue

Monthly Recurring Revenue (MRR) is the normalized monthly value of active recurring subscriptions.

For the example pricing model:

MRR = Sum of Active Subscription Monthly Prices

A Pro account contributes $49.

A Business account contributes $199.

### Average Revenue Per Paying User

ARPPU = MRR / Paying Users

This measures average recurring revenue per paying account.

### Customer Acquisition and Retention

Additional useful metrics include:

| Metric | Measurement |
|---|---|
| Customer Acquisition Cost | Acquisition expenditure per acquired customer |
| Customer Lifetime Value | Expected customer revenue or contribution over the relationship |
| Gross Revenue Retention | Recurring revenue retained before expansion |
| Net Revenue Retention | Retained recurring revenue including expansion |
| Logo Churn | Percentage of customers lost |
| Revenue Churn | Recurring revenue lost |
| Expansion MRR | Additional recurring revenue from existing customers |

The source implementations calculate selected acquisition, activation, conversion, cancellation, and revenue measurements.

They do not claim to calculate fully validated customer lifetime value or net revenue retention because those calculations require historical billing periods, acquisition costs, and appropriately defined revenue adjustments.

## 10. Account Expansion

Expansion increases revenue from an existing customer.

It differs from new customer acquisition because the customer already has an established relationship with the product.

Expansion can occur through:

- Higher subscription tiers.
- Additional collaborators.
- Increased usage limits.
- Additional storage.
- Advanced features.
- Additional workspace subscriptions.

### Implemented expansion policy

The example system applies the following rule:

A Pro account becomes eligible for Business expansion after reaching at least 50 usage units during the modeled billing period.

The price changes from $49 to $199 per month.

Incremental MRR:

$199 - $49 = $150

The implementations update the plan and record an expansion event.

A real billing system must coordinate plan changes with the billing provider, payment status, subscription proration, and entitlement updates.

## 11. Referrals and Viral Growth

Referral growth occurs when existing customers introduce new users to a product.

A referral relationship connects the newly registered user with the referring user.

The implementations record referral attribution and include referral information in growth reporting.

A referral system can measure:

- Referral registrations.
- Referral activation.
- Referral conversion.
- Referrer performance.
- Referral rewards.

A referral registration should not automatically be considered a successful referral conversion.

The business must define whether a conversion requires activation, payment, or another qualifying event.

## 12. Experimentation and Optimization

Product-led businesses frequently test onboarding flows, pricing presentation, product experiences, and activation mechanisms.

An experiment compares defined user groups.

The database implementation models:

- Experiment definitions.
- Experiment lifecycle states.
- Allocation percentages.
- Control assignments.
- Treatment assignments.

An experiment should assign users consistently and prevent a user from receiving conflicting assignments within the same experiment.

Activation and conversion outcomes can then be compared across variants.

The sample SQL provides an aggregation query for comparing activation outcomes.

A production experiment platform should also address statistical power, sample-ratio mismatches, exposure events, experiment duration, and multiple-testing effects.

## 13. Python Implementation

**File role:** Repository workflow simulation and product-growth analytics.

The Python implementation uses standard-library functionality.

| Component | Responsibility |
|---|---|
| ProductEvent | Structured behavioral events |
| User | Customer account state |
| ProductGrowthEngine | Growth lifecycle management |
| GrowthMetrics | Revenue and conversion measurements |
| PlanType | Subscription classification |
| SubscriptionStatus | Subscription lifecycle |

Important implementation mechanisms include:

- Dataclasses for structured domain objects.
- Dictionaries for user lookup.
- Sets for activation milestones.
- Enums for subscription states.
- Exceptions for invalid business operations.
- JSON export for growth reports.
- Assertions for demonstration testing.

The script demonstrates trial expiration, activation, upgrades, invitations, referrals, and account reporting.

The event collection uses an in-memory list, making the implementation suitable for learning and simulation rather than persistent production analytics.

## 14. JavaScript Implementation

**File role:** Event-driven product-growth processing.

The JavaScript implementation emphasizes event publishing, asynchronous reporting, and policy-based decisions.

| Component | Responsibility |
|---|---|
| GrowthEventBus | Event distribution |
| ProductAnalytics | Event storage and aggregation |
| GrowthPolicy | Eligibility rules |
| ProductGrowthService | Account lifecycle operations |
| GrowthError | Domain error handling |

Node.js EventEmitter distributes events to analytics listeners.

Maps provide indexed access to accounts and email addresses.

Sets maintain activation milestones.

Promises and asynchronous file operations support report export.

The implementation demonstrates separation between product operations and event analytics.

Event delivery is synchronous within the in-memory event bus. A production distributed event architecture would require durable messaging, retry policies, and transactional event publishing.

## 15. C++17 Implementation

**File role:** High-performance growth-state and eligibility engine.

The C++ implementation emphasizes explicit domain modeling and efficient in-memory evaluation.

| Component | Responsibility |
|---|---|
| User | Customer state |
| GrowthEvent | Recorded business activity |
| Pricing | Plan pricing and feature limits |
| GrowthMetrics | Aggregate measurements |
| GrowthEngine | Lifecycle and eligibility processing |

The implementation uses:

- Enumerations for subscription plans and lifecycle states.
- Structures for customer and event records.
- Maps for user and email indexing.
- Sets for activation milestones.
- Vectors for event history.
- STL algorithms for activation evaluation.
- Exceptions for business-rule failures.

Map-based lookup provides logarithmic account retrieval.

Set-based activation evaluation avoids repeated scans through all previously recorded events.

The implementation is suitable for evaluating deterministic growth policies and simulating larger customer populations.

## 16. Java 17 Implementation

**File role:** Enterprise-oriented product-growth management.

The Java implementation uses explicit domain objects, immutable event records, service boundaries, and lifecycle validation.

| Component | Responsibility |
|---|---|
| Account | Customer domain entity |
| PlanPolicy | Pricing and entitlement rules |
| GrowthEvent | Immutable business event |
| EventPublisher | Event distribution |
| GrowthService | Enterprise business operations |
| GrowthReport | Reporting data structure |

Java records provide immutable event and report structures.

Enums represent controlled business states.

The service layer manages account creation, activation, subscription changes, and expansion.

Streams and collectors support event aggregation.

The implementation also demonstrates listener failure isolation.

In a production enterprise environment, the service layer would normally integrate with transactional persistence, payment processing, authorization, audit logging, and durable messaging.

## 17. PostgreSQL Implementation

**File role:** Relational product-growth data management.

The SQL implementation provides a persistent domain model.

### Principal tables

| Table | Purpose |
|---|---|
| plans | Subscription pricing and restrictions |
| features | Product functionality |
| plan_features | Feature entitlements |
| users | Customer registration |
| workspaces | Customer workspaces |
| workspace_members | Workspace relationships |
| subscriptions | Subscription lifecycle |
| subscription_history | Subscription changes |
| product_events | Product analytics |
| onboarding_progress | Activation milestones |
| feature_usage | Product usage |
| referrals | Referral attribution |
| experiments | Experiment configuration |
| experiment_assignments | Experiment participation |

### Integrity mechanisms

Primary keys identify records.

Foreign keys enforce relationships between customers, workspaces, subscriptions, and product events.

Unique constraints prevent duplicate email addresses and duplicate experiment assignments.

Check constraints enforce valid pricing, usage quantities, subscription periods, and referral relationships.

Indexes support user-event retrieval, subscription filtering, workspace membership, and feature-usage analysis.

JSONB provides structured event properties without requiring a separate relational column for every event attribute.

### Functions and procedures

The database contains:

- `record_product_event`: Records user activity with an optional idempotency key.
- `evaluate_activation`: Determines whether activation milestones have been achieved.
- `process_expired_trials`: Processes expired trial subscriptions.
- `upgrade_workspace`: Executes a validated subscription upgrade.
- `evaluate_workspace_expansion`: Evaluates usage-based expansion.
- `get_growth_funnel`: Produces funnel-stage counts.

The subscription trigger records plan transitions and validates lifecycle changes.

Transaction boundaries ensure that related subscription and event operations can be committed or rolled back together.

### Analytical queries

The SQL file includes queries for:

- Customer acquisition.
- Activation measurement.
- Subscription retrieval.
- Revenue aggregation.
- Usage-based expansion.
- Referral performance.
- Conversion funnels.
- Customer cohorts.
- Experiment performance.

## 18. Distinctions Between Core Business Models

The following mechanisms should not be treated as interchangeable.

| Mechanism | Definition |
|---|---|
| Freemium | Permanent free access with restrictions |
| Free trial | Temporary access to product functionality |
| Onboarding | Process of introducing product functionality |
| Activation | Achievement of meaningful initial product value |
| Adoption | Continued use of product capabilities |
| Conversion | Transition to a paying customer |
| Retention | Continued customer relationship |
| Expansion | Increased revenue from an existing customer |
| Referral | Acquisition through an existing customer's recommendation |

These mechanisms are related but represent different stages and business decisions.

For example, a free-trial user may complete onboarding without becoming activated. An activated user may remain on the free plan. A paying customer may later expand or cancel.

A reliable growth model must preserve these distinctions.

## 19. Validation, Security, and Failure Handling

The implementations include validation and business-rule checks for common operational failures.

| Failure condition | Expected behavior |
|---|---|
| Invalid email | Reject registration |
| Duplicate account | Reject registration |
| Unknown user | Reject operation |
| Invalid plan | Reject upgrade |
| Incomplete activation | Reject modeled conversion |
| Feature quota exceeded | Deny additional access |
| Invalid subscription state | Reject transition |
| Expired trial | Return account to free tier |
| Insufficient usage | Reject expansion |
| Invalid referral source | Reject attribution |

### Production security requirements

A commercial implementation must also enforce:

- Server-side feature entitlements.
- Workspace-level authorization.
- Secure authentication.
- Payment-provider verification.
- Protection against duplicate billing operations.
- Rate limits on invitations and referral activity.
- Audit trails for subscription changes.
- Data retention and deletion policies.
- Protection of personal information.
- Transactional consistency between billing and account states.

The example implementations use simulated subscriptions and do not initiate actual payment transactions.

## 20. Performance and Architectural Limitations

The five implementations prioritize understandable business logic and independently executable demonstrations.

They are not interchangeable production deployments.

| Implementation | Main architectural focus | Persistence |
|---|---|---|
| Python | Growth simulation and reporting | JSON report |
| JavaScript | Event-driven processing | In-memory |
| C++17 | Eligibility and state evaluation | In-memory |
| Java 17 | Enterprise service architecture | In-memory |
| PostgreSQL | Relational persistence and analytics | Database |

For larger deployments, important architectural considerations include:

- Partitioning high-volume event tables.
- Aggregating usage periodically.
- Caching frequently accessed entitlements.
- Using durable event queues.
- Preventing concurrent subscription-update conflicts.
- Separating operational databases from analytical workloads.
- Maintaining consistent billing and subscription states.
- Tracking customer lifecycle changes over time.

The sample feature limits and usage thresholds are demonstration policies. They should be replaced with business-specific entitlement definitions and billing rules before deployment.

## 21. Cross-Language Business Logic

All five source implementations represent the same underlying business lifecycle through different technical approaches.

| Business operation | Python | JavaScript | C++17 | Java 17 | PostgreSQL |
|---|---|---|---|---|---|
| Registration | signup | signup | signup | signup | users |
| Onboarding | complete_onboarding | completeOnboarding | completeOnboarding | completeOnboarding | onboarding_progress |
| Activation | use_feature | useFeature | useFeature | useFeature | evaluate_activation |
| Conversion | upgrade | upgrade | upgrade | upgrade | upgrade_workspace |
| Trial expiration | process_trial_expirations | processExpirations | expireTrial | processTrialExpirations | process_expired_trials |
| Expansion | expand_account | expand | evaluateExpansion | evaluateExpansion | evaluate_workspace_expansion |
| Reporting | calculate_metrics | metrics | calculateMetrics | generateReport | analytical queries |

The common domain makes it possible to compare object-oriented modeling, event-driven architecture, state evaluation, service-oriented design, and relational data management without confusing the implementation mechanisms.

## 22. Practical Business Interpretation

Product-led growth depends on delivering measurable product value before and after monetization.

A large signup count does not necessarily indicate a successful growth strategy.

The more useful interpretation considers the complete customer lifecycle:

- Acquisition identifies how customers discover the product.
- Activation measures whether customers experience meaningful value.
- Engagement measures whether that value continues.
- Conversion measures whether product value supports payment.
- Retention measures whether customers continue receiving value.
- Expansion measures whether existing customers increase their investment.

A sustainable PLG operating model therefore combines product analytics, customer experience, pricing, entitlement management, subscription operations, and revenue measurement.
