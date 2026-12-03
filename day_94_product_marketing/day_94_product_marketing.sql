-- ============================================================
-- PRODUCT MARKETING MANAGEMENT AND ANALYTICS
-- PostgreSQL 14+
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS product_marketing;

SET search_path TO product_marketing, public;

-- ============================================================
-- 1. DOMAIN TYPES
-- ============================================================

CREATE TYPE campaign_status AS ENUM (
    'draft',
    'approved',
    'active',
    'paused',
    'completed'
);

CREATE TYPE marketing_channel AS ENUM (
    'email',
    'social',
    'search',
    'content',
    'webinar'
);

CREATE TYPE customer_segment AS ENUM (
    'high_engagement',
    'medium_engagement',
    'low_engagement'
);

CREATE TYPE review_decision AS ENUM (
    'pending',
    'approved',
    'rejected'
);

-- ============================================================
-- 2. PRODUCT CATALOG
-- ============================================================

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_code VARCHAR(40) NOT NULL UNIQUE,
    product_name VARCHAR(150) NOT NULL,
    category VARCHAR(100) NOT NULL,
    value_proposition TEXT NOT NULL,
    differentiator TEXT NOT NULL,
    list_price NUMERIC(14,2) NOT NULL CHECK (list_price >= 0),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. PERSONAS AND CUSTOMER SEGMENTATION
-- ============================================================

CREATE TABLE personas (
    persona_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    persona_code VARCHAR(40) NOT NULL UNIQUE,
    persona_name VARCHAR(150) NOT NULL,
    industry VARCHAR(100) NOT NULL,
    job_role VARCHAR(100) NOT NULL,
    company_size VARCHAR(50) NOT NULL,
    primary_pain_point TEXT NOT NULL,
    purchasing_motivation TEXT NOT NULL,
    preferred_channel marketing_channel NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE customers (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_code VARCHAR(40) NOT NULL UNIQUE,
    company_name VARCHAR(150) NOT NULL,
    email VARCHAR(254) NOT NULL UNIQUE,
    industry VARCHAR(100) NOT NULL,
    company_size VARCHAR(50) NOT NULL,
    annual_revenue NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (annual_revenue >= 0),
    persona_id BIGINT NOT NULL REFERENCES personas(persona_id),
    engagement_score NUMERIC(5,2) NOT NULL DEFAULT 0
        CHECK (engagement_score BETWEEN 0 AND 100),
    consent_marketing BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_customers_persona
    ON customers(persona_id);

CREATE INDEX idx_customers_engagement
    ON customers(engagement_score DESC);

CREATE INDEX idx_customers_industry
    ON customers(industry);

-- ============================================================
-- 4. POSITIONING AND MESSAGING
-- ============================================================

CREATE TABLE marketing_messages (
    message_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    message_code VARCHAR(40) NOT NULL UNIQUE,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    persona_id BIGINT NOT NULL REFERENCES personas(persona_id),
    headline VARCHAR(250) NOT NULL,
    core_message TEXT NOT NULL,
    call_to_action VARCHAR(200) NOT NULL,
    proof_point TEXT NOT NULL,
    positioning_status VARCHAR(20) NOT NULL DEFAULT 'draft'
        CHECK (
            positioning_status IN ('draft', 'approved', 'retired')
        ),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_messages_product_persona
    ON marketing_messages(product_id, persona_id);

-- ============================================================
-- 5. CAMPAIGNS
-- ============================================================

CREATE TABLE campaigns (
    campaign_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_code VARCHAR(40) NOT NULL UNIQUE,
    campaign_name VARCHAR(150) NOT NULL,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    persona_id BIGINT NOT NULL REFERENCES personas(persona_id),
    message_id BIGINT NOT NULL REFERENCES marketing_messages(message_id),
    budget NUMERIC(14,2) NOT NULL CHECK (budget > 0),
    amount_spent NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (amount_spent >= 0 AND amount_spent <= budget),
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    status campaign_status NOT NULL DEFAULT 'draft',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT campaign_date_valid
        CHECK (end_date >= start_date),

    CONSTRAINT campaign_message_consistency
        UNIQUE (campaign_id, message_id)
);

CREATE INDEX idx_campaigns_status
    ON campaigns(status);

CREATE INDEX idx_campaigns_dates
    ON campaigns(start_date, end_date);

CREATE INDEX idx_campaigns_persona
    ON campaigns(persona_id);

-- ============================================================
-- 6. CAMPAIGN CHANNEL ALLOCATION
-- ============================================================

CREATE TABLE campaign_channels (
    campaign_id BIGINT NOT NULL
        REFERENCES campaigns(campaign_id) ON DELETE CASCADE,
    channel marketing_channel NOT NULL,
    allocated_budget NUMERIC(14,2) NOT NULL
        CHECK (allocated_budget > 0),
    PRIMARY KEY (campaign_id, channel)
);

-- ============================================================
-- 7. REVIEWERS AND APPROVAL GOVERNANCE
-- ============================================================

CREATE TABLE reviewers (
    reviewer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reviewer_code VARCHAR(40) NOT NULL UNIQUE,
    reviewer_name VARCHAR(150) NOT NULL,
    department VARCHAR(100) NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE campaign_reviews (
    review_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_id BIGINT NOT NULL
        REFERENCES campaigns(campaign_id) ON DELETE CASCADE,
    reviewer_id BIGINT NOT NULL REFERENCES reviewers(reviewer_id),
    decision review_decision NOT NULL DEFAULT 'pending',
    comments TEXT,
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (campaign_id, reviewer_id)
);

CREATE INDEX idx_reviews_campaign_decision
    ON campaign_reviews(campaign_id, decision);

CREATE TABLE approval_policies (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    policy_name VARCHAR(100) NOT NULL UNIQUE,
    minimum_approvals INTEGER NOT NULL CHECK (minimum_approvals >= 0),
    minimum_conversion_rate NUMERIC(6,4) NOT NULL
        CHECK (minimum_conversion_rate BETWEEN 0 AND 1),
    minimum_roas NUMERIC(10,2) NOT NULL CHECK (minimum_roas >= 0),
    minimum_impressions BIGINT NOT NULL DEFAULT 0
        CHECK (minimum_impressions >= 0),
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE campaign_policy_assignments (
    campaign_id BIGINT NOT NULL
        REFERENCES campaigns(campaign_id) ON DELETE CASCADE,
    policy_id BIGINT NOT NULL REFERENCES approval_policies(policy_id),
    PRIMARY KEY (campaign_id, policy_id)
);

-- ============================================================
-- 8. PERFORMANCE MEASUREMENT
-- ============================================================

CREATE TABLE campaign_performance (
    performance_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_id BIGINT NOT NULL
        REFERENCES campaigns(campaign_id) ON DELETE CASCADE,
    measurement_date DATE NOT NULL,
    impressions BIGINT NOT NULL DEFAULT 0 CHECK (impressions >= 0),
    clicks BIGINT NOT NULL DEFAULT 0 CHECK (clicks >= 0),
    leads BIGINT NOT NULL DEFAULT 0 CHECK (leads >= 0),
    conversions BIGINT NOT NULL DEFAULT 0 CHECK (conversions >= 0),
    revenue NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (revenue >= 0),
    UNIQUE (campaign_id, measurement_date),

    CONSTRAINT valid_daily_funnel
        CHECK (
            clicks <= impressions
            AND leads <= clicks
            AND conversions <= leads
        )
);

CREATE INDEX idx_performance_campaign_date
    ON campaign_performance(campaign_id, measurement_date DESC);

-- ============================================================
-- 9. CAMPAIGN STATUS TRANSITION ENFORCEMENT
-- ============================================================

CREATE OR REPLACE FUNCTION validate_campaign_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status = NEW.status THEN
        RETURN NEW;
    END IF;

    IF NOT (
        (OLD.status = 'draft' AND NEW.status = 'approved')
        OR
        (OLD.status = 'approved' AND NEW.status = 'active')
        OR
        (OLD.status = 'active' AND NEW.status IN ('paused', 'completed'))
        OR
        (OLD.status = 'paused' AND NEW.status IN ('active', 'completed'))
    ) THEN
        RAISE EXCEPTION
            'Invalid campaign transition: % to %',
            OLD.status, NEW.status;
    END IF;

    NEW.updated_at = NOW();

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_campaign_transition
BEFORE UPDATE OF status ON campaigns
FOR EACH ROW
EXECUTE FUNCTION validate_campaign_transition();

-- ============================================================
-- 10. MESSAGE AND CAMPAIGN CONSISTENCY
-- ============================================================

CREATE OR REPLACE FUNCTION validate_campaign_message()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    message_product BIGINT;
    message_persona BIGINT;
BEGIN
    SELECT product_id, persona_id
    INTO message_product, message_persona
    FROM marketing_messages
    WHERE message_id = NEW.message_id;

    IF message_product IS NULL THEN
        RAISE EXCEPTION 'Marketing message does not exist';
    END IF;

    IF message_product <> NEW.product_id
       OR message_persona <> NEW.persona_id THEN
        RAISE EXCEPTION
            'Campaign product/persona does not match message positioning';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_campaign_message_validation
BEFORE INSERT OR UPDATE OF product_id, persona_id, message_id
ON campaigns
FOR EACH ROW
EXECUTE FUNCTION validate_campaign_message();

-- ============================================================
-- 11. APPROVAL VALIDATION
-- ============================================================

CREATE OR REPLACE FUNCTION validate_campaign_approval()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    required_count INTEGER;
    approved_count INTEGER;
    rejected_count INTEGER;
BEGIN
    IF NEW.status = 'approved' AND OLD.status = 'draft' THEN

        SELECT COALESCE(MAX(p.minimum_approvals), 0)
        INTO required_count
        FROM campaign_policy_assignments a
        JOIN approval_policies p
          ON p.policy_id = a.policy_id
        WHERE a.campaign_id = NEW.campaign_id
          AND p.active = TRUE;

        SELECT
            COUNT(*) FILTER (WHERE r.decision = 'approved'),
            COUNT(*) FILTER (WHERE r.decision = 'rejected')
        INTO approved_count, rejected_count
        FROM campaign_reviews r
        JOIN reviewers u
          ON u.reviewer_id = r.reviewer_id
        WHERE r.campaign_id = NEW.campaign_id
          AND u.active = TRUE;

        IF rejected_count > 0 THEN
            RAISE EXCEPTION 'Campaign has rejected reviews';
        END IF;

        IF approved_count < required_count THEN
            RAISE EXCEPTION
                'Insufficient approvals: required %, received %',
                required_count, approved_count;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_campaign_approval
BEFORE UPDATE OF status ON campaigns
FOR EACH ROW
EXECUTE FUNCTION validate_campaign_approval();

-- ============================================================
-- 12. CAMPAIGN SPEND PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE allocate_campaign_spend(
    p_campaign_id BIGINT,
    p_amount NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    current_status campaign_status;
    current_budget NUMERIC;
    current_spent NUMERIC;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Spend must be positive';
    END IF;

    SELECT status, budget, amount_spent
    INTO current_status, current_budget, current_spent
    FROM campaigns
    WHERE campaign_id = p_campaign_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Campaign does not exist';
    END IF;

    IF current_status <> 'active' THEN
        RAISE EXCEPTION 'Campaign is not active';
    END IF;

    IF current_spent + p_amount > current_budget THEN
        RAISE EXCEPTION 'Campaign budget exceeded';
    END IF;

    UPDATE campaigns
    SET amount_spent = amount_spent + p_amount,
        updated_at = NOW()
    WHERE campaign_id = p_campaign_id;
END;
$$;

-- ============================================================
-- 13. AUTOMATIC CUSTOMER SEGMENTATION VIEW
-- ============================================================

CREATE VIEW customer_segmentation AS
SELECT
    c.customer_id,
    c.customer_code,
    c.company_name,
    c.persona_id,
    c.engagement_score,
    CASE
        WHEN c.engagement_score >= 75
            THEN 'high_engagement'::customer_segment
        WHEN c.engagement_score >= 40
            THEN 'medium_engagement'::customer_segment
        ELSE 'low_engagement'::customer_segment
    END AS segment
FROM customers c;

-- ============================================================
-- 14. CAMPAIGN PERFORMANCE VIEW
-- ============================================================

CREATE VIEW campaign_performance_report AS
WITH performance_totals AS (
    SELECT
        campaign_id,
        SUM(impressions) AS impressions,
        SUM(clicks) AS clicks,
        SUM(leads) AS leads,
        SUM(conversions) AS conversions,
        SUM(revenue) AS revenue
    FROM campaign_performance
    GROUP BY campaign_id
)
SELECT
    c.campaign_id,
    c.campaign_code,
    c.campaign_name,
    c.status,
    c.budget,
    c.amount_spent,
    c.budget - c.amount_spent AS remaining_budget,
    COALESCE(p.impressions, 0) AS impressions,
    COALESCE(p.clicks, 0) AS clicks,
    COALESCE(p.leads, 0) AS leads,
    COALESCE(p.conversions, 0) AS conversions,
    COALESCE(p.revenue, 0) AS revenue,

    ROUND(
        COALESCE(p.clicks, 0)::NUMERIC /
        NULLIF(p.impressions, 0), 4
    ) AS ctr,

    ROUND(
        COALESCE(p.conversions, 0)::NUMERIC /
        NULLIF(p.leads, 0), 4
    ) AS conversion_rate,

    ROUND(
        COALESCE(p.revenue, 0) /
        NULLIF(c.amount_spent, 0), 2
    ) AS roas

FROM campaigns c
LEFT JOIN performance_totals p
    ON p.campaign_id = c.campaign_id;

-- ============================================================
-- 15. CAMPAIGN ELIGIBILITY FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION evaluate_campaign(
    p_campaign_id BIGINT
)
RETURNS TABLE (
    campaign_id BIGINT,
    eligible BOOLEAN,
    approval_count BIGINT,
    conversion_rate NUMERIC,
    roas NUMERIC,
    reasons TEXT[]
)
LANGUAGE sql
STABLE
AS $$
    WITH totals AS (
        SELECT
            c.campaign_id,
            c.status,
            c.amount_spent,
            COALESCE(SUM(cp.impressions), 0) AS impressions,
            COALESCE(SUM(cp.leads), 0) AS leads,
            COALESCE(SUM(cp.conversions), 0) AS conversions,
            COALESCE(SUM(cp.revenue), 0) AS revenue
        FROM campaigns c
        LEFT JOIN campaign_performance cp
            ON cp.campaign_id = c.campaign_id
        WHERE c.campaign_id = p_campaign_id
        GROUP BY c.campaign_id, c.status, c.amount_spent
    ),
    approvals AS (
        SELECT
            r.campaign_id,
            COUNT(*) FILTER (
                WHERE r.decision = 'approved' AND u.active
            ) AS approval_count,
            COUNT(*) FILTER (
                WHERE r.decision = 'rejected' AND u.active
            ) AS rejection_count
        FROM campaign_reviews r
        JOIN reviewers u
            ON u.reviewer_id = r.reviewer_id
        WHERE r.campaign_id = p_campaign_id
        GROUP BY r.campaign_id
    ),
    policy AS (
        SELECT
            a.campaign_id,
            COALESCE(MAX(p.minimum_approvals), 0) AS required_approvals,
            COALESCE(MAX(p.minimum_conversion_rate), 0) AS minimum_cr,
            COALESCE(MAX(p.minimum_roas), 0) AS minimum_roas,
            COALESCE(MAX(p.minimum_impressions), 0) AS minimum_impressions
        FROM campaign_policy_assignments a
        JOIN approval_policies p
            ON p.policy_id = a.policy_id
        WHERE a.campaign_id = p_campaign_id
          AND p.active
        GROUP BY a.campaign_id
    ),
    checks AS (
        SELECT
            t.*,
            COALESCE(a.approval_count, 0) AS approvals,
            COALESCE(a.rejection_count, 0) AS rejections,
            COALESCE(p.required_approvals, 0) AS required_approvals,
            COALESCE(p.minimum_cr, 0) AS minimum_cr,
            COALESCE(p.minimum_roas, 0) AS minimum_roas,
            COALESCE(p.minimum_impressions, 0) AS minimum_impressions,

            COALESCE(
                t.conversions::NUMERIC / NULLIF(t.leads, 0), 0
            ) AS actual_cr,

            COALESCE(
                t.revenue / NULLIF(t.amount_spent, 0), 0
            ) AS actual_roas

        FROM totals t
        LEFT JOIN approvals a
            ON a.campaign_id = t.campaign_id
        LEFT JOIN policy p
            ON p.campaign_id = t.campaign_id
    )
    SELECT
        c.campaign_id,

        (
            c.status = 'active'
            AND c.approvals >= c.required_approvals
            AND c.rejections = 0
            AND c.impressions >= c.minimum_impressions
            AND c.actual_cr >= c.minimum_cr
            AND c.actual_roas >= c.minimum_roas
        ) AS eligible,

        c.approvals,
        ROUND(c.actual_cr, 4),
        ROUND(c.actual_roas, 2),

        ARRAY_REMOVE(ARRAY[
            CASE WHEN c.status <> 'active'
                THEN 'Campaign is not active' END,

            CASE WHEN c.approvals < c.required_approvals
                THEN 'Insufficient approvals' END,

            CASE WHEN c.rejections > 0
                THEN 'Rejected review exists' END,

            CASE WHEN c.impressions < c.minimum_impressions
                THEN 'Insufficient impressions' END,

            CASE WHEN c.actual_cr < c.minimum_cr
                THEN 'Conversion rate below policy' END,

            CASE WHEN c.actual_roas < c.minimum_roas
                THEN 'ROAS below policy' END
        ], NULL)

    FROM checks c;
$$;

-- ============================================================
-- 16. SAMPLE PRODUCTS AND PERSONAS
-- ============================================================

INSERT INTO products (
    product_code, product_name, category,
    value_proposition, differentiator, list_price
)
VALUES (
    'PROD-001',
    'Enterprise Cloud Analytics',
    'Enterprise Software',
    'Centralized analytics for distributed operations',
    'Integrated governance and reporting',
    120000
);

INSERT INTO personas (
    persona_code, persona_name, industry,
    job_role, company_size, primary_pain_point,
    purchasing_motivation, preferred_channel
)
VALUES (
    'PER-001',
    'Enterprise IT Director',
    'Technology',
    'IT Director',
    'Large Enterprise',
    'Fragmented reporting systems',
    'Operational visibility and cost control',
    'webinar'
),
(
    'PER-002',
    'Business Operations Manager',
    'Manufacturing',
    'Operations Manager',
    'Medium Enterprise',
    'Slow operational reporting',
    'Improved reporting efficiency',
    'email'
);

INSERT INTO customers (
    customer_code, company_name, email, industry,
    company_size, annual_revenue, persona_id,
    engagement_score, consent_marketing
)
SELECT
    'CUS-001',
    'Northstar Technologies',
    'buyer@northstar.example',
    'Technology',
    'Large',
    50000000,
    persona_id,
    85,
    TRUE
FROM personas
WHERE persona_code = 'PER-001';

INSERT INTO customers (
    customer_code, company_name, email, industry,
    company_size, annual_revenue, persona_id,
    engagement_score, consent_marketing
)
SELECT
    'CUS-002',
    'Orion Systems',
    'buyer@orion.example',
    'Technology',
    'Medium',
    15000000,
    persona_id,
    35,
    TRUE
FROM personas
WHERE persona_code = 'PER-001';

INSERT INTO customers (
    customer_code, company_name, email, industry,
    company_size, annual_revenue, persona_id,
    engagement_score, consent_marketing
)
SELECT
    'CUS-003',
    'Meridian Manufacturing',
    'buyer@meridian.example',
    'Manufacturing',
    'Medium',
    8000000,
    persona_id,
    60,
    FALSE
FROM personas
WHERE persona_code = 'PER-002';

-- ============================================================
-- 17. SAMPLE MESSAGING
-- ============================================================

INSERT INTO marketing_messages (
    message_code,
    product_id,
    persona_id,
    headline,
    core_message,
    call_to_action,
    proof_point,
    positioning_status
)
SELECT
    'MSG-001',
    p.product_id,
    ps.persona_id,
    'Improve enterprise analytics',
    'Centralize operational reporting',
    'Request a product demonstration',
    'Integrated governance capabilities',
    'approved'
FROM products p
CROSS JOIN personas ps
WHERE p.product_code = 'PROD-001'
  AND ps.persona_code = 'PER-001';

-- ============================================================
-- 18. SAMPLE CAMPAIGN AND CHANNELS
-- ============================================================

INSERT INTO campaigns (
    campaign_code,
    campaign_name,
    product_id,
    persona_id,
    message_id,
    budget,
    start_date,
    end_date
)
SELECT
    'CAM-001',
    'Enterprise Analytics Launch',
    p.product_id,
    ps.persona_id,
    m.message_id,
    50000,
    DATE '2026-12-01',
    DATE '2027-01-31'
FROM products p
JOIN marketing_messages m
    ON m.product_id = p.product_id
JOIN personas ps
    ON ps.persona_id = m.persona_id
WHERE p.product_code = 'PROD-001'
  AND m.message_code = 'MSG-001'
  AND ps.persona_code = 'PER-001';

INSERT INTO campaign_channels (
    campaign_id, channel, allocated_budget
)
SELECT campaign_id, 'email', 15000
FROM campaigns WHERE campaign_code = 'CAM-001';

INSERT INTO campaign_channels (
    campaign_id, channel, allocated_budget
)
SELECT campaign_id, 'webinar', 20000
FROM campaigns WHERE campaign_code = 'CAM-001';

INSERT INTO campaign_channels (
    campaign_id, channel, allocated_budget
)
SELECT campaign_id, 'content', 15000
FROM campaigns WHERE campaign_code = 'CAM-001';

-- ============================================================
-- 19. REVIEWERS AND POLICY
-- ============================================================

INSERT INTO reviewers (
    reviewer_code, reviewer_name, department
)
VALUES
    ('REV-001', 'Marketing Director', 'Marketing'),
    ('REV-002', 'Product Director', 'Product'),
    ('REV-003', 'Finance Controller', 'Finance');

INSERT INTO approval_policies (
    policy_name,
    minimum_approvals,
    minimum_conversion_rate,
    minimum_roas,
    minimum_impressions
)
VALUES (
    'Enterprise Launch Policy',
    2,
    0.10,
    1.00,
    1000
);

INSERT INTO campaign_policy_assignments (
    campaign_id, policy_id
)
SELECT c.campaign_id, p.policy_id
FROM campaigns c
CROSS JOIN approval_policies p
WHERE c.campaign_code = 'CAM-001'
  AND p.policy_name = 'Enterprise Launch Policy';

INSERT INTO campaign_reviews (
    campaign_id, reviewer_id, decision, comments
)
SELECT c.campaign_id, r.reviewer_id, 'approved',
       'Messaging and positioning approved'
FROM campaigns c
CROSS JOIN reviewers r
WHERE c.campaign_code = 'CAM-001'
  AND r.reviewer_code IN ('REV-001', 'REV-002');

-- ============================================================
-- 20. ACTIVATE CAMPAIGN
-- ============================================================

UPDATE campaigns
SET status = 'approved'
WHERE campaign_code = 'CAM-001';

UPDATE campaigns
SET status = 'active'
WHERE campaign_code = 'CAM-001';

-- ============================================================
-- 21. RECORD CAMPAIGN SPEND
-- ============================================================

DO $$
DECLARE
    target_campaign BIGINT;
BEGIN
    SELECT campaign_id INTO target_campaign
    FROM campaigns
    WHERE campaign_code = 'CAM-001';

    CALL allocate_campaign_spend(target_campaign, 12000);
END;
$$;

-- ============================================================
-- 22. RECORD PERFORMANCE
-- ============================================================

INSERT INTO campaign_performance (
    campaign_id,
    measurement_date,
    impressions,
    clicks,
    leads,
    conversions,
    revenue
)
SELECT
    campaign_id,
    DATE '2026-12-03',
    50000,
    2500,
    400,
    40,
    160000
FROM campaigns
WHERE campaign_code = 'CAM-001';

-- ============================================================
-- 23. RETRIEVAL AND REPORTING
-- ============================================================

-- Product positioning and persona relationships.
SELECT
    p.product_name,
    ps.persona_name,
    ps.primary_pain_point,
    m.headline,
    m.core_message,
    m.call_to_action
FROM products p
JOIN marketing_messages m
    ON m.product_id = p.product_id
JOIN personas ps
    ON ps.persona_id = m.persona_id;

-- Customer segmentation.
SELECT segment, COUNT(*) AS customer_count
FROM customer_segmentation
GROUP BY segment
ORDER BY segment;

-- Campaign performance.
SELECT *
FROM campaign_performance_report
ORDER BY campaign_id;

-- Channel allocation.
SELECT
    c.campaign_name,
    cc.channel,
    cc.allocated_budget
FROM campaigns c
JOIN campaign_channels cc
    ON cc.campaign_id = c.campaign_id
ORDER BY c.campaign_name, cc.channel;

-- Persona-level campaign performance.
SELECT
    ps.persona_name,
    COUNT(DISTINCT c.campaign_id) AS campaign_count,
    SUM(COALESCE(cp.leads, 0)) AS total_leads,
    SUM(COALESCE(cp.conversions, 0)) AS total_conversions,
    SUM(COALESCE(cp.revenue, 0)) AS total_revenue
FROM personas ps
JOIN campaigns c
    ON c.persona_id = ps.persona_id
LEFT JOIN campaign_performance cp
    ON cp.campaign_id = c.campaign_id
GROUP BY ps.persona_id, ps.persona_name;

-- ============================================================
-- 24. CAMPAIGN ELIGIBILITY
-- ============================================================

SELECT *
FROM evaluate_campaign(
    (SELECT campaign_id
     FROM campaigns
     WHERE campaign_code = 'CAM-001')
);

-- ============================================================
-- 25. VALIDATION QUERIES
-- ============================================================

-- Detect campaign spending inconsistencies.
SELECT
    campaign_code,
    budget,
    amount_spent
FROM campaigns
WHERE amount_spent > budget;

-- Detect messaging and targeting inconsistencies.
SELECT
    c.campaign_code,
    c.campaign_name
FROM campaigns c
JOIN marketing_messages m
    ON m.message_id = c.message_id
WHERE c.product_id <> m.product_id
   OR c.persona_id <> m.persona_id;

-- Identify campaigns with insufficient approvals.
SELECT
    c.campaign_code,
    COUNT(r.review_id) FILTER (
        WHERE r.decision = 'approved'
    ) AS approved_reviews
FROM campaigns c
LEFT JOIN campaign_reviews r
    ON r.campaign_id = c.campaign_id
GROUP BY c.campaign_id, c.campaign_code;

-- ============================================================
-- 26. AGGREGATION AND FUNNEL ANALYSIS
-- ============================================================

WITH funnel AS (
    SELECT
        SUM(impressions) AS impressions,
        SUM(clicks) AS clicks,
        SUM(leads) AS leads,
        SUM(conversions) AS conversions
    FROM campaign_performance
)
SELECT
    impressions,
    clicks,
    leads,
    conversions,
    ROUND(clicks::NUMERIC / NULLIF(impressions, 0), 4)
        AS impression_to_click_rate,
    ROUND(leads::NUMERIC / NULLIF(clicks, 0), 4)
        AS click_to_lead_rate,
    ROUND(conversions::NUMERIC / NULLIF(leads, 0), 4)
        AS lead_to_conversion_rate
FROM funnel;

-- ============================================================
-- 27. TRANSACTION AND FAILURE HANDLING EXAMPLE
-- ============================================================

-- The nested transaction block rolls back only the attempted
-- invalid operation when its exception handler is executed.

DO $$
DECLARE
    target_campaign BIGINT;
BEGIN
    SELECT campaign_id INTO target_campaign
    FROM campaigns
    WHERE campaign_code = 'CAM-001';

    BEGIN
        CALL allocate_campaign_spend(target_campaign, 100000);

        RAISE NOTICE 'Spend operation completed';

    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'Expected spend failure: %', SQLERRM;
    END;
END;
$$;

-- ============================================================
-- 28. OPERATIONAL REPORT
-- ============================================================

SELECT
    c.campaign_code,
    c.campaign_name,
    c.status,
    c.budget,
    c.amount_spent,
    c.budget - c.amount_spent AS available_budget,
    COUNT(DISTINCT cc.channel) AS channel_count,
    COUNT(DISTINCT r.review_id) FILTER (
        WHERE r.decision = 'approved'
    ) AS approval_count,
    COALESCE(SUM(cp.conversions), 0) AS conversions,
    COALESCE(SUM(cp.revenue), 0) AS revenue
FROM campaigns c
LEFT JOIN campaign_channels cc
    ON cc.campaign_id = c.campaign_id
LEFT JOIN campaign_reviews r
    ON r.campaign_id = c.campaign_id
LEFT JOIN campaign_performance cp
    ON cp.campaign_id = c.campaign_id
GROUP BY
    c.campaign_id,
    c.campaign_code,
    c.campaign_name,
    c.status,
    c.budget,
    c.amount_spent;

COMMIT;
