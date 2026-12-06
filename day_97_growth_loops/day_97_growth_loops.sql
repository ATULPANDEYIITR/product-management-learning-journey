-- ============================================================
-- GROWTH LOOP MANAGEMENT AND ANALYTICS DATABASE
-- PostgreSQL 15+
--
-- Models:
-- Viral, content, paid, referral and product-led loops.
-- Attribution, events, experiments, economics and governance.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS growth;

SET search_path TO growth, public;

-- ------------------------------------------------------------
-- DOMAIN TYPES
-- ------------------------------------------------------------

CREATE TYPE loop_type AS ENUM (
    'viral',
    'content',
    'paid',
    'referral',
    'product_led'
);

CREATE TYPE loop_status AS ENUM (
    'draft',
    'active',
    'paused',
    'retired'
);

CREATE TYPE experiment_status AS ENUM (
    'planned',
    'running',
    'completed',
    'rejected'
);

CREATE TYPE growth_event_type AS ENUM (
    'visit',
    'signup',
    'activation',
    'invitation',
    'referral',
    'purchase',
    'content_published',
    'ad_click'
);

CREATE TYPE policy_decision AS ENUM (
    'approved',
    'rejected'
);

-- ------------------------------------------------------------
-- ORGANIZATIONS AND USERS
-- ------------------------------------------------------------

CREATE TABLE organizations (
    organization_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_name VARCHAR(150) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    external_user_key VARCHAR(120) NOT NULL,
    email_hash VARCHAR(128),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (organization_id, external_user_key)
);

-- Email addresses are not stored as plain text.
-- External user identifiers are scoped to an organization.

-- ------------------------------------------------------------
-- GROWTH LOOPS
-- ------------------------------------------------------------

CREATE TABLE growth_loops (
    loop_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    loop_name VARCHAR(150) NOT NULL,
    loop_type loop_type NOT NULL,
    status loop_status NOT NULL DEFAULT 'draft',

    conversion_rate NUMERIC(8,6) NOT NULL
        CHECK (conversion_rate BETWEEN 0 AND 1),

    outputs_per_conversion NUMERIC(12,4) NOT NULL
        CHECK (outputs_per_conversion >= 0),

    retention_rate NUMERIC(8,6) NOT NULL
        CHECK (retention_rate BETWEEN 0 AND 1),

    acquisition_cost NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (acquisition_cost >= 0),

    revenue_per_conversion NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (revenue_per_conversion >= 0),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (organization_id, loop_name)
);

CREATE INDEX idx_growth_loops_org_status
ON growth_loops(organization_id, status);

CREATE INDEX idx_growth_loops_type
ON growth_loops(loop_type);

-- ------------------------------------------------------------
-- CAMPAIGNS AND CONTENT ASSETS
-- ------------------------------------------------------------

CREATE TABLE campaigns (
    campaign_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    campaign_name VARCHAR(150) NOT NULL,
    budget NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (budget >= 0),
    actual_spend NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (actual_spend >= 0),
    starts_at TIMESTAMPTZ,
    ends_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CHECK (
        starts_at IS NULL OR ends_at IS NULL OR ends_at >= starts_at
    )
);

CREATE TABLE content_assets (
    content_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    content_title VARCHAR(250) NOT NULL,
    content_url TEXT NOT NULL,
    published_at TIMESTAMPTZ,
    impressions BIGINT NOT NULL DEFAULT 0
        CHECK (impressions >= 0),
    visits BIGINT NOT NULL DEFAULT 0
        CHECK (visits >= 0),
    conversions BIGINT NOT NULL DEFAULT 0
        CHECK (conversions >= 0)
);

CREATE INDEX idx_content_assets_loop
ON content_assets(loop_id, published_at DESC);

-- ------------------------------------------------------------
-- EXPERIMENTS
-- ------------------------------------------------------------

CREATE TABLE experiments (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    experiment_name VARCHAR(150) NOT NULL,
    hypothesis TEXT NOT NULL,
    status experiment_status NOT NULL DEFAULT 'planned',

    control_visitors BIGINT NOT NULL DEFAULT 0
        CHECK (control_visitors >= 0),

    control_conversions BIGINT NOT NULL DEFAULT 0
        CHECK (control_conversions >= 0),

    treatment_visitors BIGINT NOT NULL DEFAULT 0
        CHECK (treatment_visitors >= 0),

    treatment_conversions BIGINT NOT NULL DEFAULT 0
        CHECK (treatment_conversions >= 0),

    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,

    CHECK (control_conversions <= control_visitors),
    CHECK (treatment_conversions <= treatment_visitors),

    CHECK (
        started_at IS NULL OR
        completed_at IS NULL OR
        completed_at >= started_at
    ),

    UNIQUE (loop_id, experiment_name)
);

-- ------------------------------------------------------------
-- ATTRIBUTION AND EVENTS
-- ------------------------------------------------------------

CREATE TABLE growth_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    user_id BIGINT REFERENCES users(user_id),
    event_type growth_event_type NOT NULL,
    external_event_key VARCHAR(150) NOT NULL,
    occurred_at TIMESTAMPTZ NOT NULL,
    event_metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (organization_id, external_event_key),

    CHECK (jsonb_typeof(event_metadata) = 'object')
);

CREATE INDEX idx_growth_events_loop_time
ON growth_events(loop_id, occurred_at DESC);

CREATE INDEX idx_growth_events_type_time
ON growth_events(event_type, occurred_at DESC);

CREATE INDEX idx_growth_events_user
ON growth_events(user_id)
WHERE user_id IS NOT NULL;

CREATE INDEX idx_growth_events_metadata
ON growth_events USING GIN(event_metadata);

CREATE TABLE referral_codes (
    referral_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    inviter_user_id BIGINT NOT NULL REFERENCES users(user_id),
    referral_code VARCHAR(100) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    active BOOLEAN NOT NULL DEFAULT TRUE,

    CHECK (expires_at IS NULL OR expires_at > created_at)
);

CREATE TABLE referral_conversions (
    conversion_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    referral_id BIGINT NOT NULL REFERENCES referral_codes(referral_id),
    referred_user_id BIGINT NOT NULL REFERENCES users(user_id),
    converted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    revenue NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (revenue >= 0),

    UNIQUE (referral_id, referred_user_id)
);

-- Prevent self-referrals and duplicate referral conversions.

CREATE OR REPLACE FUNCTION validate_referral_conversion()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    owner_id BIGINT;
    code_active BOOLEAN;
    code_expiry TIMESTAMPTZ;
BEGIN
    SELECT
        inviter_user_id,
        active,
        expires_at
    INTO
        owner_id,
        code_active,
        code_expiry
    FROM referral_codes
    WHERE referral_id = NEW.referral_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Referral code does not exist';
    END IF;

    IF owner_id = NEW.referred_user_id THEN
        RAISE EXCEPTION 'Self-referrals are prohibited';
    END IF;

    IF NOT code_active THEN
        RAISE EXCEPTION 'Referral code is inactive';
    END IF;

    IF code_expiry IS NOT NULL AND code_expiry <= NEW.converted_at THEN
        RAISE EXCEPTION 'Referral code has expired';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_referral
BEFORE INSERT ON referral_conversions
FOR EACH ROW
EXECUTE FUNCTION validate_referral_conversion();

-- ------------------------------------------------------------
-- STATUS CHECKS
-- ------------------------------------------------------------

CREATE TABLE status_checks (
    check_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    check_name VARCHAR(120) NOT NULL,
    passed BOOLEAN,
    checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    details JSONB NOT NULL DEFAULT '{}'::JSONB,

    CHECK (jsonb_typeof(details) = 'object')
);

CREATE INDEX idx_status_checks_latest
ON status_checks(loop_id, check_name, checked_at DESC);

-- ------------------------------------------------------------
-- GROWTH GOVERNANCE
-- ------------------------------------------------------------

CREATE TABLE growth_policies (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    policy_name VARCHAR(150) NOT NULL,

    minimum_retention NUMERIC(8,6) NOT NULL
        CHECK (minimum_retention BETWEEN 0 AND 1),

    maximum_acquisition_cost NUMERIC(14,2) NOT NULL
        CHECK (maximum_acquisition_cost >= 0),

    require_positive_margin BOOLEAN NOT NULL DEFAULT TRUE,
    require_status_checks BOOLEAN NOT NULL DEFAULT TRUE,
    required_passing_checks INTEGER NOT NULL DEFAULT 1
        CHECK (required_passing_checks >= 0),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (organization_id, policy_name)
);

CREATE TABLE policy_assignments (
    loop_id BIGINT PRIMARY KEY REFERENCES growth_loops(loop_id),
    policy_id BIGINT NOT NULL REFERENCES growth_policies(policy_id),
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE governance_decisions (
    decision_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    loop_id BIGINT NOT NULL REFERENCES growth_loops(loop_id),
    policy_id BIGINT NOT NULL REFERENCES growth_policies(policy_id),
    decision policy_decision NOT NULL,
    reasons JSONB NOT NULL DEFAULT '[]'::JSONB,
    evaluated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CHECK (jsonb_typeof(reasons) = 'array')
);

CREATE INDEX idx_governance_decisions_loop
ON governance_decisions(loop_id, evaluated_at DESC);

-- ------------------------------------------------------------
-- AUTOMATIC UPDATE TIMESTAMPS
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION update_modified_timestamp()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_growth_loop_updated
BEFORE UPDATE ON growth_loops
FOR EACH ROW
EXECUTE FUNCTION update_modified_timestamp();

-- ------------------------------------------------------------
-- GROWTH METRICS VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW growth_loop_metrics AS
SELECT
    loop_id,
    loop_name,
    loop_type,
    status,
    conversion_rate,
    outputs_per_conversion,
    retention_rate,

    conversion_rate * outputs_per_conversion
        AS growth_coefficient,

    conversion_rate * outputs_per_conversion * retention_rate
        AS retention_adjusted_coefficient,

    conversion_rate * revenue_per_conversion
        - acquisition_cost
        AS margin_per_visitor,

    CASE
        WHEN conversion_rate * outputs_per_conversion > 1
        THEN TRUE
        ELSE FALSE
    END AS self_sustaining_before_retention

FROM growth_loops;

-- ------------------------------------------------------------
-- POLICY EVALUATION FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION evaluate_growth_loop(
    p_loop_id BIGINT
)
RETURNS TABLE (
    evaluated_loop_id BIGINT,
    decision policy_decision,
    rejection_reasons JSONB,
    growth_coefficient NUMERIC,
    contribution_margin NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    loop_record RECORD;
    policy_record RECORD;
    reasons JSONB := '[]'::JSONB;
    passing_checks INTEGER;
BEGIN
    SELECT
        gl.*,
        pa.policy_id,
        gp.minimum_retention,
        gp.maximum_acquisition_cost,
        gp.require_positive_margin,
        gp.require_status_checks,
        gp.required_passing_checks
    INTO loop_record
    FROM growth_loops gl
    JOIN policy_assignments pa ON pa.loop_id = gl.loop_id
    JOIN growth_policies gp ON gp.policy_id = pa.policy_id
    WHERE gl.loop_id = p_loop_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Loop or assigned policy not found: %', p_loop_id;
    END IF;

    IF loop_record.status <> 'active' THEN
        reasons := reasons || jsonb_build_array(
            'Growth loop is not active'
        );
    END IF;

    IF loop_record.retention_rate < loop_record.minimum_retention THEN
        reasons := reasons || jsonb_build_array(
            'Retention below policy threshold'
        );
    END IF;

    IF loop_record.acquisition_cost >
       loop_record.maximum_acquisition_cost THEN
        reasons := reasons || jsonb_build_array(
            'Acquisition cost exceeds policy threshold'
        );
    END IF;

    IF loop_record.require_positive_margin
       AND (
           loop_record.conversion_rate *
           loop_record.revenue_per_conversion -
           loop_record.acquisition_cost
       ) < 0 THEN
        reasons := reasons || jsonb_build_array(
            'Contribution margin is negative'
        );
    END IF;

    SELECT COUNT(*)
    INTO passing_checks
    FROM (
        SELECT DISTINCT ON (check_name)
            check_name,
            passed
        FROM status_checks
        WHERE loop_id = p_loop_id
        ORDER BY check_name, checked_at DESC, check_id DESC
    ) latest_checks
    WHERE passed IS TRUE;

    IF loop_record.require_status_checks
       AND passing_checks < loop_record.required_passing_checks THEN
        reasons := reasons || jsonb_build_array(
            'Required automated status checks are not satisfied'
        );
    END IF;

    RETURN QUERY
    SELECT
        p_loop_id,
        CASE
            WHEN jsonb_array_length(reasons) = 0
            THEN 'approved'::policy_decision
            ELSE 'rejected'::policy_decision
        END,
        reasons,
        loop_record.conversion_rate *
            loop_record.outputs_per_conversion,
        loop_record.conversion_rate *
            loop_record.revenue_per_conversion -
            loop_record.acquisition_cost;
END;
$$;

-- ------------------------------------------------------------
-- PROCEDURE: RECORD GOVERNANCE DECISION
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE process_growth_governance(
    p_loop_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    result RECORD;
    assigned_policy BIGINT;
BEGIN
    SELECT policy_id
    INTO assigned_policy
    FROM policy_assignments
    WHERE loop_id = p_loop_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No policy assigned to loop %', p_loop_id;
    END IF;

    SELECT *
    INTO result
    FROM evaluate_growth_loop(p_loop_id);

    INSERT INTO governance_decisions (
        loop_id,
        policy_id,
        decision,
        reasons
    )
    VALUES (
        p_loop_id,
        assigned_policy,
        result.decision,
        result.rejection_reasons
    );

    -- The decision is recorded independently of loop configuration.
    -- Rejected loops are not automatically activated.
END;
$$;

-- ------------------------------------------------------------
-- SAMPLE ORGANIZATION
-- ------------------------------------------------------------

INSERT INTO organizations (organization_name)
VALUES ('Growth Systems Enterprise');

INSERT INTO users (
    organization_id,
    external_user_key,
    email_hash
)
VALUES
    (1, 'customer-100', 'hash_customer_100'),
    (1, 'customer-200', 'hash_customer_200'),
    (1, 'customer-300', 'hash_customer_300'),
    (1, 'customer-400', 'hash_customer_400');

-- Five independent growth mechanisms.

INSERT INTO growth_loops (
    organization_id,
    loop_name,
    loop_type,
    status,
    conversion_rate,
    outputs_per_conversion,
    retention_rate,
    acquisition_cost,
    revenue_per_conversion
)
VALUES
    (1, 'Social Sharing', 'viral', 'active',
     0.12, 1.8, 0.70, 0.00, 0.00),

    (1, 'Search Content', 'content', 'active',
     0.08, 1.4, 0.75, 0.10, 25.00),

    (1, 'Paid Acquisition', 'paid', 'active',
     0.10, 1.0, 0.80, 2.50, 40.00),

    (1, 'Customer Referrals', 'referral', 'active',
     0.25, 1.5, 0.85, 0.50, 30.00),

    (1, 'Product Invitations', 'product_led', 'active',
     0.15, 2.0, 0.80, 0.20, 35.00);

INSERT INTO growth_policies (
    organization_id,
    policy_name,
    minimum_retention,
    maximum_acquisition_cost,
    require_positive_margin,
    require_status_checks,
    required_passing_checks
)
VALUES (
    1,
    'Enterprise Growth Quality',
    0.30,
    50.00,
    TRUE,
    TRUE,
    2
);

INSERT INTO policy_assignments (loop_id, policy_id)
SELECT loop_id, 1
FROM growth_loops;

-- ------------------------------------------------------------
-- CAMPAIGNS
-- ------------------------------------------------------------

INSERT INTO campaigns (
    loop_id,
    campaign_name,
    budget,
    actual_spend
)
VALUES
    (3, 'Search Acquisition Q4', 50000, 12000),
    (4, 'Customer Referral Rewards', 15000, 3500);

INSERT INTO content_assets (
    loop_id,
    content_title,
    content_url,
    published_at,
    impressions,
    visits,
    conversions
)
VALUES
    (2, 'Technical Growth Guide',
     'https://example.org/growth-guide',
     NOW() - INTERVAL '15 days', 100000, 8000, 640),

    (2, 'Product Comparison Report',
     'https://example.org/product-comparison',
     NOW() - INTERVAL '8 days', 60000, 5000, 400);

-- ------------------------------------------------------------
-- EXPERIMENTS
-- ------------------------------------------------------------

INSERT INTO experiments (
    loop_id,
    experiment_name,
    hypothesis,
    status,
    control_visitors,
    control_conversions,
    treatment_visitors,
    treatment_conversions,
    started_at,
    completed_at
)
VALUES
(
    4,
    'Referral Message Improvement',
    'A shorter invitation message increases referrals.',
    'completed',
    2000,
    400,
    2000,
    500,
    NOW() - INTERVAL '10 days',
    NOW() - INTERVAL '2 days'
),
(
    5,
    'Onboarding Invitation Test',
    'Earlier product invitations increase activation.',
    'running',
    1000,
    120,
    1000,
    160,
    NOW() - INTERVAL '3 days',
    NULL
);

-- ------------------------------------------------------------
-- REFERRAL DATA
-- ------------------------------------------------------------

INSERT INTO referral_codes (
    loop_id,
    inviter_user_id,
    referral_code,
    expires_at
)
VALUES
    (4, 1, 'REF-CUSTOMER-100', NOW() + INTERVAL '30 days');

INSERT INTO referral_conversions (
    referral_id,
    referred_user_id,
    revenue
)
VALUES
    (1, 2, 30.00),
    (1, 3, 30.00);

-- Self-referral and duplicate conversion examples are rejected
-- by the trigger and unique constraint, respectively.

-- ------------------------------------------------------------
-- EVENT INGESTION
-- ------------------------------------------------------------

INSERT INTO growth_events (
    organization_id,
    loop_id,
    user_id,
    event_type,
    external_event_key,
    occurred_at,
    event_metadata
)
VALUES
    (1, 1, 1, 'signup', 'EVT-100',
     NOW() - INTERVAL '5 days',
     '{"source":"social","campaign":"organic"}'),

    (1, 5, 1, 'activation', 'EVT-101',
     NOW() - INTERVAL '4 days',
     '{"feature":"collaboration"}'),

    (1, 4, 2, 'referral', 'EVT-102',
     NOW() - INTERVAL '3 days',
     '{"code":"REF-CUSTOMER-100"}'),

    (1, 2, 3, 'visit', 'EVT-103',
     NOW() - INTERVAL '2 days',
     '{"source":"search"}'),

    (1, 3, 4, 'ad_click', 'EVT-104',
     NOW() - INTERVAL '1 day',
     '{"channel":"paid_search"}');

-- Duplicate external event identifiers are rejected.

-- ------------------------------------------------------------
-- STATUS CHECKS
-- ------------------------------------------------------------

INSERT INTO status_checks (
    loop_id,
    check_name,
    passed,
    details
)
VALUES
    (1, 'data-integrity', TRUE, '{"records_checked":1000}'),
    (1, 'attribution-validation', TRUE, '{}'),

    (2, 'data-integrity', TRUE, '{}'),
    (2, 'attribution-validation', TRUE, '{}'),

    (3, 'data-integrity', TRUE, '{}'),
    (3, 'attribution-validation', FALSE,
     '{"failure":"Attribution mismatch"}'),

    (4, 'data-integrity', TRUE, '{}'),
    (4, 'attribution-validation', TRUE, '{}'),

    (5, 'data-integrity', TRUE, '{}'),
    (5, 'attribution-validation', TRUE, '{}');

-- ------------------------------------------------------------
-- RETRIEVAL: GROWTH LOOP PERFORMANCE
-- ------------------------------------------------------------

SELECT *
FROM growth_loop_metrics
ORDER BY growth_coefficient DESC;

-- ------------------------------------------------------------
-- AGGREGATION: PORTFOLIO PERFORMANCE
-- ------------------------------------------------------------

SELECT
    loop_type,
    COUNT(*) AS loop_count,
    ROUND(AVG(conversion_rate), 4) AS average_conversion,
    ROUND(AVG(retention_rate), 4) AS average_retention,
    ROUND(
        AVG(conversion_rate * outputs_per_conversion),
        4
    ) AS average_coefficient,
    ROUND(
        SUM(
            conversion_rate * revenue_per_conversion -
            acquisition_cost
        ),
        2
    ) AS total_margin_per_visitor
FROM growth_loops
GROUP BY loop_type
ORDER BY loop_type;

-- ------------------------------------------------------------
-- VALIDATION: EXPERIMENT LIFT
-- ------------------------------------------------------------

SELECT
    experiment_name,
    ROUND(
        control_conversions::NUMERIC /
        NULLIF(control_visitors, 0),
        4
    ) AS control_rate,

    ROUND(
        treatment_conversions::NUMERIC /
        NULLIF(treatment_visitors, 0),
        4
    ) AS treatment_rate,

    ROUND(
        treatment_conversions::NUMERIC /
        NULLIF(treatment_visitors, 0)
        -
        control_conversions::NUMERIC /
        NULLIF(control_visitors, 0),
        4
    ) AS absolute_lift

FROM experiments
WHERE status = 'completed'
AND control_visitors > 0
AND treatment_visitors > 0;

-- ------------------------------------------------------------
-- CONTENT PERFORMANCE
-- ------------------------------------------------------------

SELECT
    content_title,
    impressions,
    visits,
    conversions,
    ROUND(
        visits::NUMERIC / NULLIF(impressions, 0),
        4
    ) AS visit_rate,
    ROUND(
        conversions::NUMERIC / NULLIF(visits, 0),
        4
    ) AS conversion_rate
FROM content_assets
ORDER BY conversions DESC;

-- ------------------------------------------------------------
-- REFERRAL PERFORMANCE
-- ------------------------------------------------------------

SELECT
    rc.referral_code,
    COUNT(rconv.conversion_id) AS successful_referrals,
    COALESCE(SUM(rconv.revenue), 0) AS generated_revenue
FROM referral_codes rc
LEFT JOIN referral_conversions rconv
    ON rconv.referral_id = rc.referral_id
GROUP BY rc.referral_id, rc.referral_code
ORDER BY successful_referrals DESC;

-- ------------------------------------------------------------
-- CTE: LATEST STATUS CHECKS
-- ------------------------------------------------------------

WITH ranked_checks AS (
    SELECT
        loop_id,
        check_name,
        passed,
        checked_at,
        ROW_NUMBER() OVER (
            PARTITION BY loop_id, check_name
            ORDER BY checked_at DESC, check_id DESC
        ) AS row_number
    FROM status_checks
),
latest_checks AS (
    SELECT *
    FROM ranked_checks
    WHERE row_number = 1
)
SELECT
    gl.loop_name,
    COUNT(*) FILTER (WHERE lc.passed IS TRUE) AS passed_checks,
    COUNT(*) FILTER (WHERE lc.passed IS FALSE) AS failed_checks,
    COUNT(*) FILTER (WHERE lc.passed IS NULL) AS pending_checks
FROM growth_loops gl
LEFT JOIN latest_checks lc ON lc.loop_id = gl.loop_id
GROUP BY gl.loop_id, gl.loop_name
ORDER BY gl.loop_id;

-- ------------------------------------------------------------
-- EVALUATION: RECORD ALL POLICY DECISIONS
-- ------------------------------------------------------------

DO $$
DECLARE
    current_loop RECORD;
BEGIN
    FOR current_loop IN
        SELECT loop_id
        FROM growth_loops
        ORDER BY loop_id
    LOOP
        CALL process_growth_governance(current_loop.loop_id);
    END LOOP;
END;
$$;

SELECT
    gl.loop_name,
    gd.decision,
    gd.reasons,
    gd.evaluated_at
FROM governance_decisions gd
JOIN growth_loops gl USING (loop_id)
ORDER BY gd.evaluated_at DESC;

-- ------------------------------------------------------------
-- WORKFLOW: IDENTIFY LOOPS THAT REQUIRE ATTENTION
-- ------------------------------------------------------------

SELECT
    gl.loop_name,
    gl.status,
    gl.acquisition_cost,
    gl.retention_rate,
    gm.growth_coefficient,
    gd.reasons
FROM growth_loops gl
JOIN growth_loop_metrics gm USING (loop_id)
LEFT JOIN LATERAL (
    SELECT reasons
    FROM governance_decisions
    WHERE loop_id = gl.loop_id
    ORDER BY evaluated_at DESC
    LIMIT 1
) gd ON TRUE
WHERE gl.status <> 'active'
   OR gm.growth_coefficient <= 1
   OR gd.reasons IS NOT NULL
ORDER BY gl.loop_name;

-- ------------------------------------------------------------
-- MERGE-STYLE ELIGIBILITY: ACTIVE AND POLICY-APPROVED LOOPS
-- ------------------------------------------------------------

SELECT
    gl.loop_name,
    gl.loop_type,
    gl.status,
    latest.decision,
    CASE
        WHEN gl.status = 'active'
             AND latest.decision = 'approved'
        THEN TRUE
        ELSE FALSE
    END AS operationally_eligible
FROM growth_loops gl
LEFT JOIN LATERAL (
    SELECT decision
    FROM governance_decisions
    WHERE loop_id = gl.loop_id
    ORDER BY evaluated_at DESC
    LIMIT 1
) latest ON TRUE
ORDER BY gl.loop_id;

-- ------------------------------------------------------------
-- TRANSACTIONAL STATUS CHANGE
-- ------------------------------------------------------------

SAVEPOINT before_loop_update;

UPDATE growth_loops
SET status = 'paused'
WHERE loop_name = 'Paid Acquisition'
  AND status = 'active';

-- Verify the update before accepting it.
SELECT loop_name, status
FROM growth_loops
WHERE loop_name = 'Paid Acquisition';

RELEASE SAVEPOINT before_loop_update;

-- ------------------------------------------------------------
-- TRANSACTIONAL IDEMPOTENT EVENT INSERTION
-- ------------------------------------------------------------

INSERT INTO growth_events (
    organization_id,
    loop_id,
    user_id,
    event_type,
    external_event_key,
    occurred_at,
    event_metadata
)
VALUES (
    1,
    5,
    1,
    'purchase',
    'EVT-PURCHASE-100',
    NOW(),
    '{"amount":99.00,"currency":"INR"}'
)
ON CONFLICT (organization_id, external_event_key)
DO NOTHING;

COMMIT;
