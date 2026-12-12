/*
 * B2B Product Management
 * Enterprise Deal Readiness and Risk Assessment
 *
 * PostgreSQL 14+
 *
 * Features:
 * - Enterprise account management
 * - Stakeholder identification
 * - Procurement tracking
 * - Contract approval tracking
 * - Sales pipeline management
 * - Deal readiness scoring
 */

BEGIN;

CREATE SCHEMA IF NOT EXISTS b2b_product_management;

SET search_path TO b2b_product_management, public;

CREATE TABLE IF NOT EXISTS enterprise_accounts (
    account_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    account_name VARCHAR(150) NOT NULL UNIQUE,

    industry VARCHAR(100),

    country VARCHAR(100),

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_account_name
        CHECK (length(trim(account_name)) > 0)
);

CREATE TABLE IF NOT EXISTS enterprise_deals (
    deal_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    account_id BIGINT NOT NULL
        REFERENCES enterprise_accounts(account_id)
        ON DELETE RESTRICT,

    stage VARCHAR(30) NOT NULL,

    contract_value NUMERIC(18, 2) NOT NULL,

    currency_code VARCHAR(3) NOT NULL DEFAULT 'INR',

    sales_cycle_days INTEGER NOT NULL,

    economic_buyer_identified BOOLEAN NOT NULL DEFAULT FALSE,

    internal_champion_identified BOOLEAN NOT NULL DEFAULT FALSE,

    procurement_complete BOOLEAN NOT NULL DEFAULT FALSE,

    legal_approved BOOLEAN NOT NULL DEFAULT FALSE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_deal_stage CHECK (
        stage IN (
            'discovery',
            'evaluation',
            'proposal',
            'negotiation',
            'closed-won',
            'closed-lost'
        )
    ),

    CONSTRAINT positive_contract_value
        CHECK (contract_value > 0),

    CONSTRAINT valid_sales_cycle
        CHECK (sales_cycle_days BETWEEN 1 AND 730),

    CONSTRAINT valid_currency
        CHECK (currency_code ~ '^[A-Z]{3}$')
);

CREATE TABLE IF NOT EXISTS enterprise_stakeholders (
    stakeholder_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    deal_id BIGINT NOT NULL
        REFERENCES enterprise_deals(deal_id)
        ON DELETE CASCADE,

    full_name VARCHAR(150) NOT NULL,

    designation VARCHAR(150),

    email VARCHAR(254),

    stakeholder_role VARCHAR(30) NOT NULL,

    engagement_status VARCHAR(20) NOT NULL DEFAULT 'identified',

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_stakeholder_name
        CHECK (length(trim(full_name)) > 0),

    CONSTRAINT valid_stakeholder_role CHECK (
        stakeholder_role IN (
            'economic-buyer',
            'technical-buyer',
            'procurement',
            'legal',
            'champion',
            'end-user',
            'executive-sponsor'
        )
    ),

    CONSTRAINT valid_engagement_status CHECK (
        engagement_status IN (
            'identified',
            'contacted',
            'engaged',
            'approved',
            'rejected'
        )
    ),

    CONSTRAINT valid_email CHECK (
        email IS NULL OR
        email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
    )
);

CREATE TABLE IF NOT EXISTS procurement_milestones (
    milestone_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    deal_id BIGINT NOT NULL
        REFERENCES enterprise_deals(deal_id)
        ON DELETE CASCADE,

    milestone_name VARCHAR(150) NOT NULL,

    status VARCHAR(20) NOT NULL DEFAULT 'pending',

    due_date DATE,

    completed_at TIMESTAMPTZ,

    CONSTRAINT valid_milestone_status CHECK (
        status IN (
            'pending',
            'in-progress',
            'completed',
            'blocked'
        )
    ),

    CONSTRAINT valid_completion_date CHECK (
        status <> 'completed' OR completed_at IS NOT NULL
    )
);

CREATE TABLE IF NOT EXISTS enterprise_contracts (
    contract_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    deal_id BIGINT NOT NULL UNIQUE
        REFERENCES enterprise_deals(deal_id)
        ON DELETE CASCADE,

    contract_reference VARCHAR(100) UNIQUE,

    contract_status VARCHAR(20) NOT NULL DEFAULT 'draft',

    start_date DATE,

    end_date DATE,

    legal_approval_date DATE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_contract_status CHECK (
        contract_status IN (
            'draft',
            'under-review',
            'approved',
            'signed',
            'rejected',
            'expired'
        )
    ),

    CONSTRAINT valid_contract_dates CHECK (
        start_date IS NULL
        OR end_date IS NULL
        OR end_date >= start_date
    ),

    CONSTRAINT valid_legal_approval CHECK (
        contract_status NOT IN ('approved', 'signed')
        OR legal_approval_date IS NOT NULL
    )
);

CREATE INDEX IF NOT EXISTS idx_deals_account
    ON enterprise_deals(account_id);

CREATE INDEX IF NOT EXISTS idx_deals_stage
    ON enterprise_deals(stage);

CREATE INDEX IF NOT EXISTS idx_stakeholders_deal
    ON enterprise_stakeholders(deal_id);

CREATE INDEX IF NOT EXISTS idx_procurement_deal_status
    ON procurement_milestones(deal_id, status);

CREATE INDEX IF NOT EXISTS idx_contracts_status
    ON enterprise_contracts(contract_status);


-- Calculate enterprise deal readiness.

CREATE OR REPLACE FUNCTION assess_enterprise_deal(
    p_deal_id BIGINT
)
RETURNS TABLE (
    deal_id BIGINT,
    account_name VARCHAR,
    pipeline_stage VARCHAR,
    contract_value NUMERIC,
    readiness_score INTEGER,
    risk_level TEXT,
    contract_ready BOOLEAN,
    recommendations TEXT[]
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_deal enterprise_deals%ROWTYPE;
    v_account_name VARCHAR(150);
    v_score INTEGER := 0;
    v_risk TEXT;
    v_contract_ready BOOLEAN;
    v_recommendations TEXT[] := ARRAY[]::TEXT[];
BEGIN
    IF p_deal_id IS NULL OR p_deal_id <= 0 THEN
        RAISE EXCEPTION 'Deal ID must be positive.';
    END IF;

    SELECT d.*, a.account_name
    INTO v_deal, v_account_name
    FROM enterprise_deals d
    JOIN enterprise_accounts a
        ON a.account_id = d.account_id
    WHERE d.deal_id = p_deal_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Enterprise deal % does not exist.', p_deal_id;
    END IF;

    IF v_deal.stage = 'closed-lost' THEN
        RETURN QUERY
        SELECT
            v_deal.deal_id,
            v_account_name::VARCHAR,
            v_deal.stage::VARCHAR,
            v_deal.contract_value,
            0,
            'Closed Lost'::TEXT,
            FALSE,
            ARRAY['Review opportunity loss reasons.']::TEXT[];

        RETURN;
    END IF;

    v_score :=
        CASE WHEN v_deal.economic_buyer_identified
            THEN 25 ELSE 0 END
        +
        CASE WHEN v_deal.internal_champion_identified
            THEN 20 ELSE 0 END
        +
        CASE WHEN v_deal.procurement_complete
            THEN 20 ELSE 0 END
        +
        CASE WHEN v_deal.legal_approved
            THEN 20 ELSE 0 END
        +
        CASE
            WHEN v_deal.stage IN ('proposal', 'negotiation', 'closed-won')
                THEN 15
            ELSE 0
        END;

    v_risk := CASE
        WHEN v_score >= 75 THEN 'Low'
        WHEN v_score >= 50 THEN 'Medium'
        ELSE 'High'
    END;

    v_contract_ready :=
        v_deal.economic_buyer_identified
        AND v_deal.procurement_complete
        AND v_deal.legal_approved;

    IF NOT v_deal.economic_buyer_identified THEN
        v_recommendations := array_append(
            v_recommendations,
            'Identify and engage the economic buyer.'
        );
    END IF;

    IF NOT v_deal.internal_champion_identified THEN
        v_recommendations := array_append(
            v_recommendations,
            'Develop an internal enterprise champion.'
        );
    END IF;

    IF NOT v_deal.procurement_complete THEN
        v_recommendations := array_append(
            v_recommendations,
            'Complete procurement requirements.'
        );
    END IF;

    IF NOT v_deal.legal_approved THEN
        v_recommendations := array_append(
            v_recommendations,
            'Obtain legal and contract approval.'
        );
    END IF;

    IF v_deal.stage IN ('discovery', 'evaluation') THEN
        v_recommendations := array_append(
            v_recommendations,
            'Advance technical and business evaluation.'
        );
    END IF;

    IF v_deal.sales_cycle_days >= 180 THEN
        v_recommendations := array_append(
            v_recommendations,
            'Investigate extended sales cycle and decision blockers.'
        );
    END IF;

    IF cardinality(v_recommendations) = 0 THEN
        v_recommendations := ARRAY[
            'Maintain stakeholder alignment and prepare contract execution.'
        ];
    END IF;

    RETURN QUERY
    SELECT
        v_deal.deal_id,
        v_account_name::VARCHAR,
        v_deal.stage::VARCHAR,
        v_deal.contract_value,
        v_score,
        v_risk,
        v_contract_ready,
        v_recommendations;
END;
$$;


-- Create a dashboard view for enterprise deal monitoring.

CREATE OR REPLACE VIEW enterprise_deal_dashboard AS
SELECT
    d.deal_id,
    a.account_name,
    a.industry,
    d.stage,
    d.contract_value,
    d.currency_code,
    d.sales_cycle_days,
    d.economic_buyer_identified,
    d.internal_champion_identified,
    d.procurement_complete,
    d.legal_approved,

    CASE
        WHEN d.stage = 'closed-lost' THEN 0
        ELSE
            CASE WHEN d.economic_buyer_identified THEN 25 ELSE 0 END
            +
            CASE WHEN d.internal_champion_identified THEN 20 ELSE 0 END
            +
            CASE WHEN d.procurement_complete THEN 20 ELSE 0 END
            +
            CASE WHEN d.legal_approved THEN 20 ELSE 0 END
            +
            CASE WHEN d.stage IN (
                'proposal', 'negotiation', 'closed-won'
            ) THEN 15 ELSE 0 END
    END AS readiness_score,

    CASE
        WHEN d.stage = 'closed-lost' THEN 'Closed Lost'
        WHEN (
            CASE WHEN d.economic_buyer_identified THEN 25 ELSE 0 END
            +
            CASE WHEN d.internal_champion_identified THEN 20 ELSE 0 END
            +
            CASE WHEN d.procurement_complete THEN 20 ELSE 0 END
            +
            CASE WHEN d.legal_approved THEN 20 ELSE 0 END
            +
            CASE WHEN d.stage IN (
                'proposal', 'negotiation', 'closed-won'
            ) THEN 15 ELSE 0 END
        ) >= 75 THEN 'Low'
        WHEN (
            CASE WHEN d.economic_buyer_identified THEN 25 ELSE 0 END
            +
            CASE WHEN d.internal_champion_identified THEN 20 ELSE 0 END
            +
            CASE WHEN d.procurement_complete THEN 20 ELSE 0 END
            +
            CASE WHEN d.legal_approved THEN 20 ELSE 0 END
            +
            CASE WHEN d.stage IN (
                'proposal', 'negotiation', 'closed-won'
            ) THEN 15 ELSE 0 END
        ) >= 50 THEN 'Medium'
        ELSE 'High'
    END AS risk_level

FROM enterprise_deals d
JOIN enterprise_accounts a
    ON a.account_id = d.account_id;


-- Insert demonstration enterprise account.

INSERT INTO enterprise_accounts (
    account_name,
    industry,
    country
)
VALUES (
    'Acme Enterprise Solutions',
    'Technology',
    'India'
)
ON CONFLICT (account_name) DO NOTHING;


-- Insert demonstration opportunity.

INSERT INTO enterprise_deals (
    account_id,
    stage,
    contract_value,
    currency_code,
    sales_cycle_days,
    economic_buyer_identified,
    internal_champion_identified,
    procurement_complete,
    legal_approved
)
SELECT
    account_id,
    'negotiation',
    2500000.00,
    'INR',
    120,
    TRUE,
    TRUE,
    TRUE,
    FALSE
FROM enterprise_accounts
WHERE account_name = 'Acme Enterprise Solutions'
AND NOT EXISTS (
    SELECT 1
    FROM enterprise_deals d
    WHERE d.account_id = enterprise_accounts.account_id
      AND d.stage = 'negotiation'
);


-- Demonstration stakeholder records.

INSERT INTO enterprise_stakeholders (
    deal_id,
    full_name,
    designation,
    email,
    stakeholder_role,
    engagement_status
)
SELECT
    d.deal_id,
    'Enterprise Decision Maker',
    'Chief Financial Officer',
    'cfo@example.com',
    'economic-buyer',
    'engaged'
FROM enterprise_deals d
JOIN enterprise_accounts a
    ON a.account_id = d.account_id
WHERE a.account_name = 'Acme Enterprise Solutions'
AND NOT EXISTS (
    SELECT 1
    FROM enterprise_stakeholders s
    WHERE s.deal_id = d.deal_id
      AND s.email = 'cfo@example.com'
);


-- Demonstration procurement milestone.

INSERT INTO procurement_milestones (
    deal_id,
    milestone_name,
    status,
    completed_at
)
SELECT
    d.deal_id,
    'Vendor Qualification',
    'completed',
    CURRENT_TIMESTAMP
FROM enterprise_deals d
JOIN enterprise_accounts a
    ON a.account_id = d.account_id
WHERE a.account_name = 'Acme Enterprise Solutions'
AND NOT EXISTS (
    SELECT 1
    FROM procurement_milestones p
    WHERE p.deal_id = d.deal_id
      AND p.milestone_name = 'Vendor Qualification'
);


COMMIT;


-- View enterprise pipeline.

SELECT *
FROM b2b_product_management.enterprise_deal_dashboard
ORDER BY readiness_score DESC, contract_value DESC;


-- Assess individual opportunity.
-- Replace 1 with the required deal_id.

SELECT *
FROM b2b_product_management.assess_enterprise_deal(1);
