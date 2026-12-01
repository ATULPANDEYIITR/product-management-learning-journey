/*
===============================================================================
GO-TO-MARKET STRATEGY MANAGEMENT DATABASE
===============================================================================

Product scenario:
SentinelSphere - B2B cybersecurity SaaS.

Target geography:
India.

Primary customer:
Mid-market technology organizations.

Database:
PostgreSQL 14+

Functional domains:
1. Market research and segmentation
2. Target market and ICP qualification
3. Competitive positioning
4. Messaging management
5. Marketing channels and budget allocation
6. Pricing and commercial economics
7. Launch planning and task dependencies
8. Marketing funnel and KPI measurement
9. Campaign performance
10. Launch eligibility and management reporting

The script creates an independent schema and sample dataset.
*/

BEGIN;

CREATE SCHEMA IF NOT EXISTS gtm;

SET search_path TO gtm, public;

-- ============================================================================
-- 1. DOMAIN TYPES
-- ============================================================================

CREATE TYPE segment_type AS ENUM (
    'startup',
    'mid_market',
    'enterprise',
    'government'
);

CREATE TYPE campaign_channel AS ENUM (
    'content',
    'search',
    'linkedin',
    'partnership',
    'direct_sales',
    'webinar'
);

CREATE TYPE launch_stage AS ENUM (
    'research',
    'validation',
    'pre_launch',
    'launch',
    'growth'
);

CREATE TYPE task_status AS ENUM (
    'planned',
    'in_progress',
    'completed',
    'blocked'
);

CREATE TYPE campaign_status AS ENUM (
    'planned',
    'active',
    'paused',
    'completed'
);

-- ============================================================================
-- 2. MARKET RESEARCH
-- ============================================================================

CREATE TABLE market_segments (
    segment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    segment_name VARCHAR(150) NOT NULL UNIQUE,
    segment_category segment_type NOT NULL,

    estimated_customers BIGINT NOT NULL
        CHECK (estimated_customers >= 0),

    average_annual_contract NUMERIC(14,2) NOT NULL
        CHECK (average_annual_contract >= 0),

    pain_intensity SMALLINT NOT NULL
        CHECK (pain_intensity BETWEEN 1 AND 10),

    purchase_readiness SMALLINT NOT NULL
        CHECK (purchase_readiness BETWEEN 1 AND 10),

    competition_intensity SMALLINT NOT NULL
        CHECK (competition_intensity BETWEEN 1 AND 10),

    accessibility_score SMALLINT NOT NULL
        CHECK (accessibility_score BETWEEN 1 AND 10),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CHECK (
        segment_name = TRIM(segment_name)
        AND LENGTH(segment_name) > 0
    )
);

CREATE TABLE ideal_customer_profiles (
    icp_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    profile_name VARCHAR(150) NOT NULL UNIQUE,

    industry VARCHAR(100) NOT NULL,

    minimum_employees INTEGER NOT NULL
        CHECK (minimum_employees >= 0),

    maximum_employees INTEGER NOT NULL,

    minimum_annual_revenue NUMERIC(16,2) NOT NULL
        CHECK (minimum_annual_revenue >= 0),

    requires_security_team BOOLEAN NOT NULL DEFAULT FALSE,

    regulatory_requirements TEXT[] NOT NULL DEFAULT '{}',

    active BOOLEAN NOT NULL DEFAULT TRUE,

    CHECK (maximum_employees >= minimum_employees)
);

CREATE TABLE customer_accounts (
    account_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    account_name VARCHAR(200) NOT NULL UNIQUE,

    segment_id BIGINT REFERENCES market_segments(segment_id),

    industry VARCHAR(100) NOT NULL,

    employee_count INTEGER NOT NULL
        CHECK (employee_count >= 0),

    annual_revenue NUMERIC(16,2) NOT NULL
        CHECK (annual_revenue >= 0),

    has_security_team BOOLEAN NOT NULL DEFAULT FALSE,

    geography VARCHAR(100) NOT NULL DEFAULT 'India',

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_accounts_segment
    ON customer_accounts(segment_id);

CREATE INDEX idx_accounts_industry
    ON customer_accounts(industry);

CREATE INDEX idx_accounts_revenue
    ON customer_accounts(annual_revenue DESC);

-- ============================================================================
-- 3. POSITIONING AND COMPETITIVE INTELLIGENCE
-- ============================================================================

CREATE TABLE positioning_statements (
    positioning_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    product_name VARCHAR(150) NOT NULL,

    market_category VARCHAR(200) NOT NULL,

    target_audience TEXT NOT NULL,

    customer_problem TEXT NOT NULL,

    solution_description TEXT NOT NULL,

    differentiation TEXT NOT NULL,

    status VARCHAR(20) NOT NULL DEFAULT 'draft'
        CHECK (status IN ('draft', 'validated', 'approved', 'retired')),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE positioning_evidence (
    evidence_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    positioning_id BIGINT NOT NULL
        REFERENCES positioning_statements(positioning_id)
        ON DELETE CASCADE,

    evidence_type VARCHAR(50) NOT NULL,

    evidence_description TEXT NOT NULL,

    validation_status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (
            validation_status IN (
                'pending',
                'verified',
                'rejected'
            )
        ),

    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE competitor_profiles (
    competitor_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    competitor_name VARCHAR(150) NOT NULL UNIQUE,

    market_position VARCHAR(100),

    pricing_model VARCHAR(100),

    strengths TEXT[] NOT NULL DEFAULT '{}',

    weaknesses TEXT[] NOT NULL DEFAULT '{}',

    evidence_source TEXT,

    last_reviewed DATE NOT NULL DEFAULT CURRENT_DATE
);

-- ============================================================================
-- 4. MESSAGING FRAMEWORK
-- ============================================================================

CREATE TABLE marketing_messages (
    message_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    positioning_id BIGINT NOT NULL
        REFERENCES positioning_statements(positioning_id),

    audience VARCHAR(150) NOT NULL,

    headline VARCHAR(300) NOT NULL,

    value_proposition TEXT NOT NULL,

    proof_point TEXT,

    call_to_action VARCHAR(300) NOT NULL,

    channel campaign_channel,

    approved BOOLEAN NOT NULL DEFAULT FALSE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_messages_audience
    ON marketing_messages(audience, approved);

-- ============================================================================
-- 5. CHANNEL STRATEGY AND BUDGETS
-- ============================================================================

CREATE TABLE marketing_channels (
    channel_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    channel_name campaign_channel NOT NULL UNIQUE,

    channel_description TEXT,

    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE marketing_budgets (
    budget_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    budget_period DATE NOT NULL,

    total_budget NUMERIC(16,2) NOT NULL
        CHECK (total_budget > 0),

    currency CHAR(3) NOT NULL DEFAULT 'INR',

    approved_by VARCHAR(150),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (budget_period, currency)
);

CREATE TABLE campaigns (
    campaign_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    campaign_name VARCHAR(200) NOT NULL UNIQUE,

    channel_id BIGINT NOT NULL
        REFERENCES marketing_channels(channel_id),

    budget_id BIGINT NOT NULL
        REFERENCES marketing_budgets(budget_id),

    segment_id BIGINT
        REFERENCES market_segments(segment_id),

    allocated_budget NUMERIC(16,2) NOT NULL
        CHECK (allocated_budget >= 0),

    expected_leads INTEGER NOT NULL DEFAULT 0
        CHECK (expected_leads >= 0),

    expected_conversion_rate NUMERIC(6,5) NOT NULL DEFAULT 0
        CHECK (
            expected_conversion_rate BETWEEN 0 AND 1
        ),

    annual_revenue_per_customer NUMERIC(16,2) NOT NULL
        CHECK (annual_revenue_per_customer >= 0),

    actual_spend NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (actual_spend >= 0),

    actual_leads INTEGER NOT NULL DEFAULT 0
        CHECK (actual_leads >= 0),

    actual_customers INTEGER NOT NULL DEFAULT 0
        CHECK (actual_customers >= 0),

    status campaign_status NOT NULL DEFAULT 'planned',

    start_date DATE,

    end_date DATE,

    CHECK (
        start_date IS NULL OR
        end_date IS NULL OR
        end_date >= start_date
    )
);

CREATE INDEX idx_campaign_status
    ON campaigns(status, start_date);

CREATE INDEX idx_campaign_channel
    ON campaigns(channel_id);

-- ============================================================================
-- 6. PRICING AND COMMERCIAL ECONOMICS
-- ============================================================================

CREATE TABLE pricing_tiers (
    pricing_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    tier_name VARCHAR(100) NOT NULL UNIQUE,

    monthly_price NUMERIC(14,2) NOT NULL
        CHECK (monthly_price > 0),

    annual_discount NUMERIC(5,4) NOT NULL DEFAULT 0
        CHECK (
            annual_discount >= 0
            AND annual_discount < 1
        ),

    onboarding_fee NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (onboarding_fee >= 0),

    estimated_monthly_service_cost NUMERIC(14,2) NOT NULL
        CHECK (estimated_monthly_service_cost >= 0),

    target_gross_margin NUMERIC(5,4) NOT NULL
        CHECK (
            target_gross_margin >= 0
            AND target_gross_margin <= 1
        ),

    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE customer_subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    account_id BIGINT NOT NULL
        REFERENCES customer_accounts(account_id),

    pricing_id BIGINT NOT NULL
        REFERENCES pricing_tiers(pricing_id),

    monthly_price NUMERIC(14,2) NOT NULL
        CHECK (monthly_price > 0),

    start_date DATE NOT NULL,

    end_date DATE,

    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (
            status IN ('active', 'cancelled', 'expired')
        ),

    CHECK (
        end_date IS NULL OR end_date >= start_date
    )
);

CREATE INDEX idx_subscriptions_account
    ON customer_subscriptions(account_id, status);

-- ============================================================================
-- 7. LAUNCH MANAGEMENT
-- ============================================================================

CREATE TABLE product_launches (
    launch_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    product_name VARCHAR(150) NOT NULL,

    geography VARCHAR(100) NOT NULL,

    launch_date DATE NOT NULL,

    launch_status VARCHAR(20) NOT NULL DEFAULT 'planning'
        CHECK (
            launch_status IN (
                'planning',
                'approved',
                'launched',
                'cancelled'
            )
        ),

    launch_budget NUMERIC(16,2) NOT NULL
        CHECK (launch_budget >= 0),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE launch_tasks (
    task_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    launch_id BIGINT NOT NULL
        REFERENCES product_launches(launch_id)
        ON DELETE CASCADE,

    task_name VARCHAR(200) NOT NULL,

    stage launch_stage NOT NULL,

    owner VARCHAR(150) NOT NULL,

    due_date DATE NOT NULL,

    status task_status NOT NULL DEFAULT 'planned',

    dependency_task_id BIGINT,

    UNIQUE (launch_id, task_name),

    FOREIGN KEY (dependency_task_id)
        REFERENCES launch_tasks(task_id)
        DEFERRABLE INITIALLY IMMEDIATE,

    CHECK (
        dependency_task_id IS NULL
        OR dependency_task_id <> task_id
    )
);

CREATE INDEX idx_launch_tasks_status
    ON launch_tasks(launch_id, status, due_date);

-- ============================================================================
-- 8. FUNNEL AND KPI DATA
-- ============================================================================

CREATE TABLE marketing_funnel (
    funnel_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    campaign_id BIGINT NOT NULL
        REFERENCES campaigns(campaign_id),

    reporting_date DATE NOT NULL,

    impressions BIGINT NOT NULL DEFAULT 0
        CHECK (impressions >= 0),

    website_visitors BIGINT NOT NULL DEFAULT 0
        CHECK (website_visitors >= 0),

    leads BIGINT NOT NULL DEFAULT 0
        CHECK (leads >= 0),

    qualified_leads BIGINT NOT NULL DEFAULT 0
        CHECK (qualified_leads >= 0),

    opportunities BIGINT NOT NULL DEFAULT 0
        CHECK (opportunities >= 0),

    customers BIGINT NOT NULL DEFAULT 0
        CHECK (customers >= 0),

    revenue NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (revenue >= 0),

    marketing_spend NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (marketing_spend >= 0),

    UNIQUE (campaign_id, reporting_date),

    CHECK (website_visitors <= impressions),
    CHECK (leads <= website_visitors),
    CHECK (qualified_leads <= leads),
    CHECK (opportunities <= qualified_leads),
    CHECK (customers <= opportunities)
);

CREATE INDEX idx_funnel_reporting_date
    ON marketing_funnel(reporting_date);

-- ============================================================================
-- 9. BUDGET INTEGRITY TRIGGER
-- ============================================================================

CREATE OR REPLACE FUNCTION enforce_campaign_budget()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    approved_budget NUMERIC(16,2);
    existing_allocation NUMERIC(16,2);
BEGIN
    SELECT total_budget
    INTO approved_budget
    FROM marketing_budgets
    WHERE budget_id = NEW.budget_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Marketing budget does not exist.';
    END IF;

    SELECT COALESCE(SUM(allocated_budget), 0)
    INTO existing_allocation
    FROM campaigns
    WHERE budget_id = NEW.budget_id
      AND campaign_id IS DISTINCT FROM NEW.campaign_id;

    IF existing_allocation + NEW.allocated_budget > approved_budget THEN
        RAISE EXCEPTION
            'Campaign allocation (%) exceeds approved budget (%)',
            existing_allocation + NEW.allocated_budget,
            approved_budget;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_campaign_budget
BEFORE INSERT OR UPDATE OF allocated_budget, budget_id
ON campaigns
FOR EACH ROW
EXECUTE FUNCTION enforce_campaign_budget();

-- ============================================================================
-- 10. LAUNCH DEPENDENCY VALIDATION
-- ============================================================================

CREATE OR REPLACE FUNCTION validate_launch_task_dependency()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    dependency_launch_id BIGINT;
BEGIN
    IF NEW.dependency_task_id IS NULL THEN
        RETURN NEW;
    END IF;

    SELECT launch_id
    INTO dependency_launch_id
    FROM launch_tasks
    WHERE task_id = NEW.dependency_task_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Dependency task does not exist.';
    END IF;

    IF dependency_launch_id <> NEW.launch_id THEN
        RAISE EXCEPTION
            'Dependencies must belong to the same launch.';
    END IF;

    IF NEW.status = 'completed' THEN
        IF NOT EXISTS (
            SELECT 1
            FROM launch_tasks
            WHERE task_id = NEW.dependency_task_id
              AND status = 'completed'
        ) THEN
            RAISE EXCEPTION
                'Dependency task must be completed first.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_launch_dependency
BEFORE INSERT OR UPDATE
ON launch_tasks
FOR EACH ROW
EXECUTE FUNCTION validate_launch_task_dependency();

-- ============================================================================
-- 11. VIEWS
-- ============================================================================

CREATE VIEW market_attractiveness AS
SELECT
    segment_id,
    segment_name,
    segment_category,
    estimated_customers,
    average_annual_contract,
    estimated_customers * average_annual_contract
        AS estimated_market_value,

    ROUND((
        pain_intensity * 0.30 +
        purchase_readiness * 0.25 +
        accessibility_score * 0.25 +
        (11 - competition_intensity) * 0.20
    )::NUMERIC, 2) AS attractiveness_score

FROM market_segments;

CREATE VIEW campaign_performance AS
SELECT
    c.campaign_id,
    c.campaign_name,
    mc.channel_name,
    c.allocated_budget,
    c.actual_spend,
    c.expected_leads,
    c.actual_leads,
    c.actual_customers,

    CASE
        WHEN c.actual_customers > 0
        THEN ROUND(
            c.actual_spend / c.actual_customers,
            2
        )
        ELSE NULL
    END AS actual_cac,

    CASE
        WHEN c.actual_spend > 0
        THEN ROUND(
            (
                c.actual_customers *
                c.annual_revenue_per_customer -
                c.actual_spend
            ) / c.actual_spend,
            4
        )
        ELSE NULL
    END AS estimated_marketing_roi,

    c.status

FROM campaigns c
JOIN marketing_channels mc
    ON mc.channel_id = c.channel_id;

CREATE VIEW launch_progress AS
SELECT
    l.launch_id,
    l.product_name,
    l.launch_date,
    COUNT(t.task_id) AS total_tasks,

    COUNT(t.task_id) FILTER (
        WHERE t.status = 'completed'
    ) AS completed_tasks,

    ROUND(
        COALESCE(
            COUNT(t.task_id) FILTER (
                WHERE t.status = 'completed'
            )::NUMERIC /
            NULLIF(COUNT(t.task_id), 0) * 100,
            0
        ),
        2
    ) AS completion_percentage

FROM product_launches l
LEFT JOIN launch_tasks t
    ON t.launch_id = l.launch_id

GROUP BY
    l.launch_id,
    l.product_name,
    l.launch_date;

-- ============================================================================
-- 12. ICP ELIGIBILITY FUNCTION
-- ============================================================================

CREATE OR REPLACE FUNCTION evaluate_icp(
    p_account_id BIGINT,
    p_icp_id BIGINT
)
RETURNS TABLE (
    account_name VARCHAR,
    eligible BOOLEAN,
    reason TEXT
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    account_record RECORD;
    policy_record RECORD;
BEGIN
    SELECT *
    INTO account_record
    FROM customer_accounts
    WHERE account_id = p_account_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Customer account does not exist.';
    END IF;

    SELECT *
    INTO policy_record
    FROM ideal_customer_profiles
    WHERE icp_id = p_icp_id
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active ICP policy does not exist.';
    END IF;

    account_name := account_record.account_name;

    eligible :=
        LOWER(account_record.industry) =
            LOWER(policy_record.industry)
        AND account_record.employee_count >=
            policy_record.minimum_employees
        AND account_record.employee_count <=
            policy_record.maximum_employees
        AND account_record.annual_revenue >=
            policy_record.minimum_annual_revenue
        AND (
            NOT policy_record.requires_security_team
            OR account_record.has_security_team
        );

    reason := CASE
        WHEN eligible THEN 'Matches all ICP criteria.'
        ELSE 'One or more ICP requirements are not satisfied.'
    END;

    RETURN NEXT;
END;
$$;

-- ============================================================================
-- 13. LAUNCH APPROVAL FUNCTION
-- ============================================================================

CREATE OR REPLACE FUNCTION evaluate_launch_readiness(
    p_launch_id BIGINT
)
RETURNS TABLE (
    ready BOOLEAN,
    total_tasks BIGINT,
    completed_tasks BIGINT,
    incomplete_tasks BIGINT
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM product_launches
        WHERE launch_id = p_launch_id
    ) THEN
        RAISE EXCEPTION 'Launch does not exist.';
    END IF;

    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE status = 'completed')
    INTO
        total_tasks,
        completed_tasks
    FROM launch_tasks
    WHERE launch_id = p_launch_id;

    incomplete_tasks := total_tasks - completed_tasks;

    ready :=
        total_tasks > 0
        AND incomplete_tasks = 0;

    RETURN NEXT;
END;
$$;

-- ============================================================================
-- 14. SAMPLE MASTER DATA
-- ============================================================================

INSERT INTO market_segments (
    segment_name,
    segment_category,
    estimated_customers,
    average_annual_contract,
    pain_intensity,
    purchase_readiness,
    competition_intensity,
    accessibility_score
)
VALUES
(
    'Indian Mid-Market Technology',
    'mid_market',
    12000,
    450000,
    9, 8, 6, 9
),
(
    'Large Enterprises',
    'enterprise',
    2500,
    1800000,
    9, 7, 8, 6
),
(
    'Technology Startups',
    'startup',
    18000,
    150000,
    7, 7, 7, 9
),
(
    'Government Organizations',
    'government',
    1500,
    2500000,
    9, 5, 8, 4
);

INSERT INTO ideal_customer_profiles (
    profile_name,
    industry,
    minimum_employees,
    maximum_employees,
    minimum_annual_revenue,
    requires_security_team,
    regulatory_requirements
)
VALUES (
    'Mid-Market Technology ICP',
    'technology',
    100,
    2000,
    50000000,
    TRUE,
    ARRAY['ISO 27001', 'CERT-In']
);

INSERT INTO customer_accounts (
    account_name,
    segment_id,
    industry,
    employee_count,
    annual_revenue,
    has_security_team,
    geography
)
SELECT
    'Alpha Technologies',
    segment_id,
    'technology',
    450,
    250000000,
    TRUE,
    'India'
FROM market_segments
WHERE segment_name = 'Indian Mid-Market Technology';

INSERT INTO customer_accounts (
    account_name,
    segment_id,
    industry,
    employee_count,
    annual_revenue,
    has_security_team
)
SELECT
    'Beta Startup',
    segment_id,
    'technology',
    30,
    10000000,
    FALSE
FROM market_segments
WHERE segment_name = 'Technology Startups';

INSERT INTO customer_accounts (
    account_name,
    segment_id,
    industry,
    employee_count,
    annual_revenue,
    has_security_team
)
SELECT
    'Gamma Systems',
    segment_id,
    'technology',
    1200,
    800000000,
    TRUE
FROM market_segments
WHERE segment_name = 'Indian Mid-Market Technology';

INSERT INTO positioning_statements (
    product_name,
    market_category,
    target_audience,
    customer_problem,
    solution_description,
    differentiation,
    status
)
VALUES (
    'SentinelSphere',
    'Cloud Security and Attack Surface Management',
    'Indian mid-market technology companies',
    'Limited visibility into exposed digital assets',
    'Continuous asset discovery and prioritized risk visibility',
    'Connects exposure discovery with actionable risk prioritization',
    'validated'
);

INSERT INTO positioning_evidence (
    positioning_id,
    evidence_type,
    evidence_description,
    validation_status
)
SELECT
    positioning_id,
    'pilot_measurement',
    'Measured asset discovery coverage',
    'verified'
FROM positioning_statements
WHERE product_name = 'SentinelSphere';

INSERT INTO positioning_evidence (
    positioning_id,
    evidence_type,
    evidence_description,
    validation_status
)
SELECT
    positioning_id,
    'customer_outcome',
    'Documented remediation outcomes',
    'pending'
FROM positioning_statements
WHERE product_name = 'SentinelSphere';

INSERT INTO competitor_profiles (
    competitor_name,
    market_position,
    pricing_model,
    strengths,
    weaknesses,
    evidence_source
)
VALUES
(
    'Enterprise Security Vendor A',
    'Established enterprise provider',
    'Enterprise subscription',
    ARRAY['Broad integrations', 'Established distribution'],
    ARRAY['Complex procurement', 'Higher deployment effort'],
    'Internal competitive assessment'
),
(
    'Cloud Security Vendor B',
    'Cloud-native specialist',
    'Usage-based subscription',
    ARRAY['Cloud visibility', 'Automation'],
    ARRAY['Limited local support'],
    'Internal competitive assessment'
);

INSERT INTO marketing_messages (
    positioning_id,
    audience,
    headline,
    value_proposition,
    proof_point,
    call_to_action,
    channel,
    approved
)
SELECT
    positioning_id,
    'CISOs',
    'Know what is exposed before attackers find it.',
    'Continuous asset discovery and prioritized exposure visibility.',
    'Measured discovery coverage and documented pilot results.',
    'Request a security exposure assessment',
    'linkedin',
    TRUE
FROM positioning_statements
WHERE product_name = 'SentinelSphere';

INSERT INTO marketing_messages (
    positioning_id,
    audience,
    headline,
    value_proposition,
    proof_point,
    call_to_action,
    channel,
    approved
)
SELECT
    positioning_id,
    'CFOs',
    'Improve security visibility with predictable costs.',
    'Prioritize exposure management with transparent pricing.',
    'Documented service economics and annual subscription pricing.',
    'Schedule an executive demonstration',
    'content',
    TRUE
FROM positioning_statements
WHERE product_name = 'SentinelSphere';

-- ============================================================================
-- 15. CHANNEL MASTER DATA AND BUDGET
-- ============================================================================

INSERT INTO marketing_channels (
    channel_name,
    channel_description
)
VALUES
('content', 'Technical reports, articles and case studies'),
('search', 'Paid search and search-driven acquisition'),
('linkedin', 'Professional audience acquisition'),
('partnership', 'Security integrators and referral partners'),
('direct_sales', 'Account-based outbound selling'),
('webinar', 'Educational and product demonstration events');

INSERT INTO marketing_budgets (
    budget_period,
    total_budget,
    currency,
    approved_by
)
VALUES (
    DATE '2027-03-01',
    2000000,
    'INR',
    'Head of Marketing'
);

INSERT INTO campaigns (
    campaign_name,
    channel_id,
    budget_id,
    segment_id,
    allocated_budget,
    expected_leads,
    expected_conversion_rate,
    annual_revenue_per_customer,
    status,
    start_date,
    end_date
)
SELECT
    data.campaign_name,
    channel.channel_id,
    budget.budget_id,
    segment.segment_id,
    data.allocated_budget,
    data.expected_leads,
    data.conversion_rate,
    450000,
    'planned',
    DATE '2027-01-15',
    DATE '2027-03-31'
FROM (
    VALUES
    (
        'LinkedIn Acquisition',
        'linkedin'::campaign_channel,
        'Indian Mid-Market Technology',
        400000::NUMERIC,
        800,
        0.025::NUMERIC
    ),
    (
        'Content Acquisition',
        'content'::campaign_channel,
        'Indian Mid-Market Technology',
        250000::NUMERIC,
        500,
        0.03::NUMERIC
    ),
    (
        'Channel Partner Campaign',
        'partnership'::campaign_channel,
        'Indian Mid-Market Technology',
        450000::NUMERIC,
        300,
        0.08::NUMERIC
    ),
    (
        'Direct Sales Campaign',
        'direct_sales'::campaign_channel,
        'Indian Mid-Market Technology',
        500000::NUMERIC,
        200,
        0.12::NUMERIC
    ),
    (
        'Security Webinar',
        'webinar'::campaign_channel,
        'Indian Mid-Market Technology',
        200000::NUMERIC,
        400,
        0.04::NUMERIC
    ),
    (
        'Search Acquisition',
        'search'::campaign_channel,
        'Indian Mid-Market Technology',
        200000::NUMERIC,
        600,
        0.02::NUMERIC
    )
) AS data(
    campaign_name,
    channel_name,
    segment_name,
    allocated_budget,
    expected_leads,
    conversion_rate
)
JOIN marketing_channels channel
    ON channel.channel_name = data.channel_name
JOIN market_segments segment
    ON segment.segment_name = data.segment_name
CROSS JOIN marketing_budgets budget
WHERE budget.budget_period = DATE '2027-03-01';

-- ============================================================================
-- 16. PRICING MASTER DATA
-- ============================================================================

INSERT INTO pricing_tiers (
    tier_name,
    monthly_price,
    annual_discount,
    onboarding_fee,
    estimated_monthly_service_cost,
    target_gross_margin
)
VALUES
(
    'Professional',
    25000,
    0.10,
    50000,
    9000,
    0.60
),
(
    'Business',
    45000,
    0.12,
    100000,
    14000,
    0.65
),
(
    'Enterprise',
    120000,
    0.15,
    250000,
    36000,
    0.65
);

-- ============================================================================
-- 17. PRODUCT LAUNCH AND TASK DATA
-- ============================================================================

INSERT INTO product_launches (
    product_name,
    geography,
    launch_date,
    launch_status,
    launch_budget
)
VALUES (
    'SentinelSphere',
    'India',
    DATE '2027-03-01',
    'planning',
    2000000
);

INSERT INTO launch_tasks (
    launch_id,
    task_name,
    stage,
    owner,
    due_date
)
SELECT
    launch_id,
    'Customer interviews',
    'research',
    'Product Marketing',
    DATE '2027-01-05'
FROM product_launches
WHERE product_name = 'SentinelSphere';

INSERT INTO launch_tasks (
    launch_id,
    task_name,
    stage,
    owner,
    due_date,
    dependency_task_id
)
SELECT
    l.launch_id,
    'ICP validation',
    'validation',
    'Sales Strategy',
    DATE '2027-01-15',
    research.task_id
FROM product_launches l
JOIN launch_tasks research
    ON research.launch_id = l.launch_id
   AND research.task_name = 'Customer interviews'
WHERE l.product_name = 'SentinelSphere';

INSERT INTO launch_tasks (
    launch_id,
    task_name,
    stage,
    owner,
    due_date,
    dependency_task_id
)
SELECT
    l.launch_id,
    'Pilot deployment',
    'validation',
    'Engineering',
    DATE '2027-01-30',
    icp.task_id
FROM product_launches l
JOIN launch_tasks icp
    ON icp.launch_id = l.launch_id
   AND icp.task_name = 'ICP validation'
WHERE l.product_name = 'SentinelSphere';

INSERT INTO launch_tasks (
    launch_id,
    task_name,
    stage,
    owner,
    due_date,
    dependency_task_id
)
SELECT
    l.launch_id,
    'Positioning validation',
    'pre_launch',
    'Marketing',
    DATE '2027-02-05',
    icp.task_id
FROM product_launches l
JOIN launch_tasks icp
    ON icp.launch_id = l.launch_id
   AND icp.task_name = 'ICP validation'
WHERE l.product_name = 'SentinelSphere';

INSERT INTO launch_tasks (
    launch_id,
    task_name,
    stage,
    owner,
    due_date,
    dependency_task_id
)
SELECT
    l.launch_id,
    'Sales enablement',
    'pre_launch',
    'Sales Operations',
    DATE '2027-02-15',
    pilot.task_id
FROM product_launches l
JOIN launch_tasks pilot
    ON pilot.launch_id = l.launch_id
   AND pilot.task_name = 'Pilot deployment'
WHERE l.product_name = 'SentinelSphere';

INSERT INTO launch_tasks (
    launch_id,
    task_name,
    stage,
    owner,
    due_date,
    dependency_task_id
)
SELECT
    l.launch_id,
    'Public launch',
    'launch',
    'Marketing',
    DATE '2027-03-01',
    enablement.task_id
FROM product_launches l
JOIN launch_tasks enablement
    ON enablement.launch_id = l.launch_id
   AND enablement.task_name = 'Sales enablement'
WHERE l.product_name = 'SentinelSphere';

-- ============================================================================
-- 18. FUNNEL SAMPLE DATA
-- ============================================================================

INSERT INTO marketing_funnel (
    campaign_id,
    reporting_date,
    impressions,
    website_visitors,
    leads,
    qualified_leads,
    opportunities,
    customers,
    revenue,
    marketing_spend
)
SELECT
    campaign_id,
    DATE '2027-03-15',
    250000,
    15000,
    1200,
    360,
    120,
    24,
    10800000,
    2000000
FROM campaigns
WHERE campaign_name = 'Direct Sales Campaign';

-- ============================================================================
-- 19. SAMPLE SUBSCRIPTION
-- ============================================================================

INSERT INTO customer_subscriptions (
    account_id,
    pricing_id,
    monthly_price,
    start_date,
    status
)
SELECT
    account.account_id,
    pricing.pricing_id,
    pricing.monthly_price,
    DATE '2027-03-01',
    'active'
FROM customer_accounts account
CROSS JOIN pricing_tiers pricing
WHERE account.account_name = 'Alpha Technologies'
  AND pricing.tier_name = 'Business';

COMMIT;

-- ============================================================================
-- 20. RETRIEVAL: PRIORITY MARKETS
-- ============================================================================

SELECT
    segment_name,
    segment_category,
    estimated_customers,
    estimated_market_value,
    attractiveness_score
FROM market_attractiveness
ORDER BY attractiveness_score DESC;

-- ============================================================================
-- 21. RETRIEVAL: ICP EVALUATION
-- ============================================================================

SELECT *
FROM evaluate_icp(
    (
        SELECT account_id
        FROM customer_accounts
        WHERE account_name = 'Alpha Technologies'
    ),
    (
        SELECT icp_id
        FROM ideal_customer_profiles
        WHERE profile_name = 'Mid-Market Technology ICP'
    )
);

-- ============================================================================
-- 22. VALIDATION: PRICING ECONOMICS
-- ============================================================================

SELECT
    tier_name,
    monthly_price,
    annual_discount,
    monthly_price * 12 * (1 - annual_discount)
        + onboarding_fee AS annual_contract_value,

    ROUND(
        (
            monthly_price - estimated_monthly_service_cost
        ) / monthly_price * 100,
        2
    ) AS gross_margin_percentage,

    (
        (
            monthly_price - estimated_monthly_service_cost
        ) / monthly_price
    ) >= target_gross_margin AS margin_target_met

FROM pricing_tiers
ORDER BY monthly_price;

-- ============================================================================
-- 23. AGGREGATION: CHANNEL ALLOCATION
-- ============================================================================

SELECT
    mc.channel_name,
    COUNT(c.campaign_id) AS campaign_count,
    SUM(c.allocated_budget) AS allocated_budget,
    SUM(c.expected_leads) AS expected_leads,

    SUM(
        c.expected_leads *
        c.expected_conversion_rate
    ) AS expected_customers,

    SUM(
        c.expected_leads *
        c.expected_conversion_rate *
        c.annual_revenue_per_customer
    ) AS expected_annual_revenue

FROM campaigns c
JOIN marketing_channels mc
    ON mc.channel_id = c.channel_id

GROUP BY mc.channel_name
ORDER BY allocated_budget DESC;

-- ============================================================================
-- 24. VALIDATION: TOTAL BUDGET UTILIZATION
-- ============================================================================

SELECT
    b.budget_period,
    b.total_budget,
    COALESCE(SUM(c.allocated_budget), 0) AS allocated_budget,

    b.total_budget -
    COALESCE(SUM(c.allocated_budget), 0) AS remaining_budget,

    ROUND(
        COALESCE(SUM(c.allocated_budget), 0) /
        b.total_budget * 100,
        2
    ) AS utilization_percentage

FROM marketing_budgets b
LEFT JOIN campaigns c
    ON c.budget_id = b.budget_id

GROUP BY b.budget_id, b.budget_period, b.total_budget;

-- ============================================================================
-- 25. PERFORMANCE: CUSTOMER ACQUISITION COST
-- ============================================================================

SELECT
    campaign_name,
    actual_spend,
    actual_customers,

    CASE
        WHEN actual_customers = 0 THEN NULL
        ELSE ROUND(
            actual_spend / actual_customers,
            2
        )
    END AS customer_acquisition_cost

FROM campaigns
ORDER BY customer_acquisition_cost NULLS LAST;

-- ============================================================================
-- 26. FUNNEL AGGREGATION
-- ============================================================================

WITH funnel_totals AS (
    SELECT
        SUM(impressions) AS impressions,
        SUM(website_visitors) AS visitors,
        SUM(leads) AS leads,
        SUM(qualified_leads) AS qualified_leads,
        SUM(opportunities) AS opportunities,
        SUM(customers) AS customers,
        SUM(revenue) AS revenue,
        SUM(marketing_spend) AS marketing_spend
    FROM marketing_funnel
)
SELECT
    impressions,
    visitors,
    leads,
    qualified_leads,
    opportunities,
    customers,

    ROUND(
        visitors::NUMERIC /
        NULLIF(impressions, 0) * 100,
        2
    ) AS visitor_conversion_percentage,

    ROUND(
        leads::NUMERIC /
        NULLIF(visitors, 0) * 100,
        2
    ) AS lead_conversion_percentage,

    ROUND(
        qualified_leads::NUMERIC /
        NULLIF(leads, 0) * 100,
        2
    ) AS lead_qualification_percentage,

    ROUND(
        customers::NUMERIC /
        NULLIF(opportunities, 0) * 100,
        2
    ) AS customer_conversion_percentage,

    ROUND(
        marketing_spend /
        NULLIF(customers, 0),
        2
    ) AS acquisition_cost,

    revenue

FROM funnel_totals;

-- ============================================================================
-- 27. REPORTING: LAUNCH PROGRESS
-- ============================================================================

SELECT *
FROM launch_progress
ORDER BY launch_date;

-- ============================================================================
-- 28. WORKFLOW: ELIGIBILITY TO LAUNCH
-- ============================================================================

SELECT *
FROM evaluate_launch_readiness(
    (
        SELECT launch_id
        FROM product_launches
        WHERE product_name = 'SentinelSphere'
    )
);

-- ============================================================================
-- 29. WORKFLOW: TASK COMPLETION
-- ============================================================================
-- This transaction completes the first task and then the dependent task.
-- The trigger prevents completion before dependency completion.

BEGIN;

UPDATE launch_tasks
SET status = 'completed'
WHERE task_name = 'Customer interviews'
  AND launch_id = (
      SELECT launch_id
      FROM product_launches
      WHERE product_name = 'SentinelSphere'
  );

UPDATE launch_tasks
SET status = 'completed'
WHERE task_name = 'ICP validation'
  AND launch_id = (
      SELECT launch_id
      FROM product_launches
      WHERE product_name = 'SentinelSphere'
  );

COMMIT;

-- ============================================================================
-- 30. REPORTING: POSITIONING EVIDENCE
-- ============================================================================

SELECT
    p.product_name,
    p.market_category,
    p.target_audience,
    p.differentiation,
    e.evidence_type,
    e.evidence_description,
    e.validation_status

FROM positioning_statements p
LEFT JOIN positioning_evidence e
    ON e.positioning_id = p.positioning_id

ORDER BY p.positioning_id, e.evidence_id;

-- ============================================================================
-- 31. REPORTING: APPROVED MESSAGING
-- ============================================================================

SELECT
    audience,
    headline,
    value_proposition,
    proof_point,
    call_to_action,
    channel

FROM marketing_messages
WHERE approved = TRUE
ORDER BY audience;

-- ============================================================================
-- 32. EXAMPLE OF A SAFE TRANSACTIONAL BUDGET UPDATE
-- ============================================================================

BEGIN;

UPDATE campaigns
SET allocated_budget = allocated_budget + 10000
WHERE campaign_name = 'Content Acquisition'
  AND allocated_budget + 10000 <= 300000;

-- The trigger independently checks the complete budget allocation.
-- If the approved budget is exceeded, the statement fails.

COMMIT;

-- ============================================================================
-- 33. OPERATIONAL MONITORING
-- ============================================================================

SELECT
    campaign_name,
    status,
    allocated_budget,
    actual_spend,
    expected_leads,
    actual_leads,
    actual_customers,

    CASE
        WHEN allocated_budget = 0 THEN NULL
        ELSE ROUND(
            actual_spend / allocated_budget * 100,
            2
        )
    END AS budget_consumption_percentage

FROM campaigns
ORDER BY actual_spend DESC;

-- ============================================================================
-- 34. GOVERNANCE: INCOMPLETE LAUNCH TASKS
-- ============================================================================

SELECT
    l.product_name,
    t.task_name,
    t.stage,
    t.owner,
    t.due_date,
    t.status

FROM launch_tasks t
JOIN product_launches l
    ON l.launch_id = t.launch_id

WHERE t.status <> 'completed'

ORDER BY t.due_date;

-- ============================================================================
-- 35. GOVERNANCE: MARGIN EXCEPTIONS
-- ============================================================================

SELECT
    tier_name,
    monthly_price,
    estimated_monthly_service_cost,
    target_gross_margin,

    (
        monthly_price - estimated_monthly_service_cost
    ) / monthly_price AS actual_gross_margin

FROM pricing_tiers

WHERE (
    monthly_price - estimated_monthly_service_cost
) / monthly_price < target_gross_margin;

-- ============================================================================
-- END OF SCRIPT
-- ============================================================================
