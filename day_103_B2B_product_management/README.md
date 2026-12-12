# B2B Product Management: Enterprise Deal Management System

## 1. Project Overview

This project implements an enterprise B2B product management and sales opportunity assessment system.

The application evaluates enterprise purchasing opportunities by considering buyers, stakeholders, procurement requirements, contractual approvals, sales pipeline stages, and contract values.

It helps product managers, sales managers, account executives, and enterprise business development teams understand opportunity readiness and identify commercial risks.

## 2. Problem Statement

Enterprise B2B sales involve multiple decision-makers, lengthy procurement processes, technical evaluations, financial approvals, and contractual negotiations.

A sales opportunity can appear commercially attractive but still fail because:

- The economic buyer has not been identified.
- Internal stakeholders are not aligned.
- No internal champion supports the product.
- Procurement requirements remain incomplete.
- Legal teams have not approved contractual terms.
- Sales cycles exceed expected timelines.
- Enterprise purchasing decisions are delayed.

The system provides a standardized way to assess these factors.

## 3. Project Objectives

1. Manage enterprise sales opportunities.
2. Identify important enterprise purchasing stakeholders.
3. Track procurement readiness.
4. Monitor contract approval requirements.
5. Evaluate enterprise sales pipeline progression.
6. Calculate deal readiness scores.
7. Classify opportunity risks.
8. Generate actionable recommendations.
9. Support enterprise sales prioritization.
10. Provide structured information for management reporting.

## 4. Functional Scope

### 4.1 Enterprise Account Management

Maintain enterprise customer information:

- Account name
- Industry
- Country
- Account creation date

### 4.2 Enterprise Buyer Management

Identify and track the economic buyer.

The economic buyer controls or influences the purchasing budget and financial approval.

### 4.3 Stakeholder Management

The system recognizes seven stakeholder categories:

| Stakeholder | Responsibility |
|---|---|
| Economic Buyer | Financial purchasing decision |
| Technical Buyer | Technical evaluation |
| Procurement | Vendor selection and purchasing |
| Legal | Contractual and compliance review |
| Champion | Internal product advocate |
| End User | Operational product usage |
| Executive Sponsor | Senior management support |

Stakeholder engagement statuses:

- Identified
- Contacted
- Engaged
- Approved
- Rejected

### 4.4 Sales Pipeline Management

Supported sales stages:

| Stage | Description |
|---|---|
| Discovery | Understanding customer requirements |
| Evaluation | Technical and business assessment |
| Proposal | Commercial proposal submitted |
| Negotiation | Commercial and contractual negotiations |
| Closed Won | Successful opportunity |
| Closed Lost | Unsuccessful opportunity |

### 4.5 Procurement Management

Track enterprise procurement milestones.

Examples:

- Vendor registration
- Vendor qualification
- Request for Proposal
- Technical evaluation
- Commercial evaluation
- Purchase approval
- Purchase order issuance

Each milestone supports:

- Pending
- In Progress
- Completed
- Blocked

### 4.6 Contract Management

Monitor contractual requirements:

- Contract reference
- Contract status
- Start date
- End date
- Legal approval date

Supported contract statuses:

- Draft
- Under Review
- Approved
- Signed
- Rejected
- Expired

## 5. Deal Readiness Assessment Model

The system calculates an opportunity readiness score out of 100.

| Assessment Factor | Weight |
|---|---:|
| Economic Buyer Identified | 25 |
| Internal Champion Identified | 20 |
| Procurement Complete | 20 |
| Legal Approval | 20 |
| Proposal or Negotiation Stage | 15 |
| Total | 100 |

### Scoring Formula

Readiness Score = Buyer Score + Champion Score + Procurement Score + Legal Score + Pipeline Score

Each criterion receives its full allocated score when satisfied and zero otherwise.

The pipeline score is awarded when the opportunity reaches proposal, negotiation, or closed-won.

### Risk Classification

| Score | Risk Classification |
|---|---|
| 75-100 | Low |
| 50-74 | Medium |
| 0-49 | High |

Closed-lost opportunities receive a separate Closed Lost classification.

### Contract Readiness

An opportunity is contract-ready when all three conditions are satisfied:

1. Economic buyer identified.
2. Procurement complete.
3. Legal approval obtained.

A high readiness score does not independently establish contract readiness.

## 6. Recommendation Engine

The system generates recommendations based on missing requirements.

Examples:

| Condition | Recommendation |
|---|---|
| Economic buyer missing | Identify and engage the economic buyer |
| Champion missing | Develop an internal enterprise champion |
| Procurement incomplete | Complete procurement requirements |
| Legal approval missing | Obtain legal and contract approval |
| Discovery or evaluation stage | Advance technical and business evaluation |
| Sales cycle at least 180 days | Investigate delays and decision blockers |

Recommendations are generated independently for each applicable condition.

## 7. Repository Structure

Recommended project structure:

    B2B-PRODUCT-MANAGEMENT/
    |
    |-- enterprise_deal_manager.py
    |-- enterprise_deal_manager.js
    |-- enterprise_deal_manager.cpp
    |-- EnterpriseDealManager.java
    |-- enterprise_deal_manager.sql
    |-- README.md

Each implementation operates independently.

## 8. Implementation Details

### Python 3

Uses:

- argparse for command-line arguments
- Decimal for financial values
- Dictionary-based assessment
- JSON for structured output
- Exception handling for invalid inputs

Run:

    python enterprise_deal_manager.py --account "Acme Enterprise" --stage negotiation --contract-value 2500000 --sales-cycle-days 120 --economic-buyer yes --champion yes --procurement-complete yes --legal-approved no

### JavaScript

Requirements:

- Node.js
- CommonJS module support

Uses:

- Native JavaScript objects
- Number validation
- Boolean parsing
- JSON serialization
- Exception handling

Run:

    node enterprise_deal_manager.js '{"account":"Acme Enterprise","stage":"negotiation","contract_value":2500000,"sales_cycle_days":120,"economic_buyer":"yes","champion":"yes","procurement_complete":"yes","legal_approved":"no"}'

### C++17

Requirements:

- GCC or Clang with C++17 support

Uses:

- Structures for deal information
- Maps for pipeline validation
- Vectors for recommendations
- Standard exceptions
- Native stream-based input and output

Compile:

    g++ -std=c++17 -O2 -Wall -Wextra enterprise_deal_manager.cpp -o enterprise_deal_manager

Run:

    ./enterprise_deal_manager

On Windows:

    enterprise_deal_manager.exe

### Java 17

Requirements:

- JDK 17 or later

Uses:

- Records for immutable data structures
- BigDecimal for financial precision
- Map for pipeline validation
- ArrayList for recommendations
- Scanner for command-line input
- Exception handling

Compile:

    javac EnterpriseDealManager.java

Run:

    java EnterpriseDealManager

### PostgreSQL

Requirements:

- PostgreSQL 14 or later

The SQL implementation creates:

1. enterprise_accounts
2. enterprise_deals
3. enterprise_stakeholders
4. procurement_milestones
5. enterprise_contracts

It also creates:

- Assessment function
- Enterprise dashboard view
- Database constraints
- Supporting indexes
- Demonstration records

Execute:

    psql -U postgres -d your_database -f enterprise_deal_manager.sql

View opportunities:

    SELECT *
    FROM b2b_product_management.enterprise_deal_dashboard;

Assess an opportunity:

    SELECT *
    FROM b2b_product_management.assess_enterprise_deal(1);

## 9. Input Validation

All implementations validate the following:

| Input | Validation |
|---|---|
| Account | Required, maximum 150 characters |
| Pipeline Stage | Must match supported stages |
| Contract Value | Positive finite numeric value |
| Sales Cycle | Integer between 1 and 730 |
| Economic Buyer | Boolean value |
| Internal Champion | Boolean value |
| Procurement | Boolean value |
| Legal Approval | Boolean value |

The database applies additional constraints to account references, stakeholder roles, milestone statuses, currency codes, and contract dates.

## 10. Security Considerations

Recommended production improvements:

- Use role-based access control.
- Restrict enterprise account visibility.
- Encrypt confidential contract information.
- Protect stakeholder contact information.
- Use parameterized database queries.
- Implement authentication and authorization.
- Maintain audit logs for commercial decisions.
- Protect financial information in transit and at rest.
- Avoid storing credentials in source code.
- Apply retention policies to customer information.
- Validate all external API inputs.
- Restrict access to signed contracts.

The demonstration system does not implement authentication, encryption, or external integrations.

## 11. Edge Cases

The implementations handle:

- Missing mandatory information.
- Invalid pipeline stages.
- Negative contract values.
- Non-finite numeric values.
- Invalid Boolean inputs.
- Invalid sales cycle durations.
- Missing economic buyers.
- Missing internal champions.
- Incomplete procurement.
- Missing legal approval.
- Closed-lost opportunities.
- Long-running enterprise sales cycles.
- Nonexistent database deal identifiers.

## 12. Complexity Analysis

Let:

- n = Number of stakeholders.
- m = Number of procurement milestones.
- d = Number of enterprise deals.

### Deal Assessment

The readiness calculation uses a fixed number of Boolean checks.

Time Complexity: O(1)

Space Complexity: O(1), excluding recommendation storage.

### Stakeholder Management

In-memory stakeholder traversal:

Time Complexity: O(n)

Space Complexity: O(n) when storing stakeholder records.

### Procurement Tracking

In-memory milestone traversal:

Time Complexity: O(m)

Space Complexity: O(m) when storing milestone records.

### Database Dashboard

A dashboard query processes the selected deal records.

Without effective indexing, a full table scan can require O(d) time.

With suitable indexes, filtering can be approximately O(log d), depending on query selectivity and the database execution plan.

### Sorting Opportunities

Sorting d opportunities:

Time Complexity: O(d log d)

Space Complexity: O(d) for an in-memory sorting implementation.

## 13. Performance Considerations

- Use indexed foreign keys and filtering columns.
- Avoid unnecessary stakeholder queries.
- Paginate enterprise opportunity dashboards.
- Use database-side filtering for large datasets.
- Use NUMERIC or BigDecimal for financial calculations.
- Cache frequently accessed account information where appropriate.
- Use asynchronous processing for external procurement integrations.
- Monitor database query execution plans.

## 14. Testing Strategy

Recommended test scenarios:

| Test | Expected Result |
|---|---|
| All readiness criteria satisfied | Score 100, Low risk |
| Only economic buyer satisfied | Score 25, High risk |
| Buyer and champion identified | Score 45, High risk |
| Buyer, champion and procurement complete | Score 65, Medium risk |
| All criteria except legal approval | Score 80, Low risk |
| Discovery with no criteria satisfied | Score 0, High risk |
| Closed-lost opportunity | Closed Lost |
| Negative contract value | Validation error |
| Invalid pipeline stage | Validation error |
| Sales cycle above 730 days | Validation error |
| Missing procurement approval | Contract not ready |

## 15. Important Technical Limitations

This project is a decision-support demonstration, not a complete enterprise CRM or CPQ platform.

The readiness score is a deterministic rule-based indicator. It is not a statistically calibrated probability of winning a deal.

The current assessment model does not independently calculate:

- Customer lifetime value
- Customer acquisition cost
- Weighted pipeline revenue
- Renewal probability
- Churn probability
- Discount approval limits
- Contract profitability
- Sales forecasting accuracy
- Competitor win probability

The contract readiness flag measures three defined prerequisites. It does not establish that every contractual or regulatory obligation has been fulfilled.

The SQL stakeholder and procurement tables maintain detailed operational records, while the initial scoring model uses the opportunity-level Boolean fields. Production systems should reconcile these fields with authoritative workflow records.

## 16. Future Enhancements

1. Enterprise CRM integration.
2. Salesforce and HubSpot integration.
3. Procurement workflow automation.
4. Contract lifecycle management.
5. Electronic signature integration.
6. Multi-currency contract valuation.
7. Stakeholder relationship mapping.
8. Enterprise account health scoring.
9. Weighted revenue forecasting.
10. Customer lifetime value analysis.
11. AI-assisted sales recommendations.
12. Automated renewal monitoring.
13. Enterprise product usage analytics.
14. Role-based management dashboards.
15. Historical deal conversion analysis.

## 17. Learning Outcomes

This project demonstrates practical concepts in:

- B2B product management
- Enterprise sales management
- Enterprise procurement
- Stakeholder relationship management
- Contract lifecycle management
- Business process automation
- Commercial risk assessment
- Rule-based decision systems
- Database normalization
- SQL functions and views
- Cross-language software development
- Input validation and application security
- Performance optimization

## 18. Conclusion

The Enterprise Deal Management System provides a structured approach to evaluating B2B enterprise sales opportunities.

It connects buyer identification, stakeholder engagement, procurement completion, legal approval, and sales pipeline progression into one consistent assessment model.

The six implementations provide independent solutions in Python, JavaScript, C++17, Java 17, and PostgreSQL, supported by a common technical specification.
