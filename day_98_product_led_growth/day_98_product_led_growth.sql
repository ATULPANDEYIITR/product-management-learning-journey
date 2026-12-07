-- ============================================================
-- PRODUCT-LED GROWTH MANAGEMENT DATABASE
-- PostgreSQL 15+
--
-- Domains:
-- 1. Freemium acquisition
-- 2. Free trial management
-- 3. User activation
-- 4. Self-service subscriptions
-- 5. Product usage and entitlements
-- 6. Account expansion
-- 7. Referral attribution
-- 8. Retention and revenue analytics
-- ============================================================

BEGIN;

DROP SCHEMA IF EXISTS product_growth CASCADE;

CREATE SCHEMA product_growth;

SET search_path TO product_growth, public;

-- ============================================================
-- 1. DOMAIN TYPES
-- ============================================================

CREATE TYPE plan_type AS ENUM (
    'free',
    'trial',
    'pro',
    'business'
);

CREATE TYPE subscription_status AS ENUM (
    'none',
    'trialing',
    'active',
    'expired',
    'cancelled'
);

CREATE TYPE event_type AS ENUM (
    'signup',
    'onboarding_started',
    'onboarding_completed',
    'feature_used',
    'activation',
    'trial_started',
    'trial_expired',
    'upgrade',
    'downgrade',
    'expansion',
    'cancellation',
    'referral',
    'invitation_sent'
);

CREATE TYPE experiment_status AS ENUM (
    'draft',
    'running',
    'completed',
    'paused'
);

-- ============================================================
-- 2. PRICING AND ENTITLEMENTS
-- ============================================================

CREATE TABLE plans (
    plan_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    plan_code plan_type NOT NULL UNIQUE,

    monthly_price NUMERIC(12,2) NOT NULL
        CHECK (monthly_price >= 0),

    feature_limit INTEGER NOT NULL
        CHECK (feature_limit > 0),

    trial_days INTEGER NOT NULL DEFAULT 0
        CHECK (trial_days BETWEEN 0 AND 90),

    is_paid BOOLEAN NOT NULL DEFAULT FALSE,

    CHECK (
        (plan_code IN ('free', 'trial') AND is_paid = FALSE)
        OR
        (plan_code IN ('pro', 'business') AND is_paid = TRUE)
    )
);

INSERT INTO plans (
    plan_code,
    monthly_price,
    feature_limit,
    trial_days,
    is_paid
)
VALUES
    ('free', 0, 3, 0, FALSE),
    ('trial', 0, 20, 14, FALSE),
    ('pro', 49, 100, 0, TRUE),
    ('business', 199, 1000, 0, TRUE);

CREATE TABLE features (
    feature_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    feature_code VARCHAR(80) NOT NULL UNIQUE,
    description TEXT NOT NULL,
    is_activation_feature BOOLEAN NOT NULL DEFAULT FALSE
);

INSERT INTO features (
    feature_code,
    description,
    is_activation_feature
)
VALUES
    ('project_created', 'Create the first project', TRUE),
    ('report_generated', 'Generate the first report', TRUE),
    ('collaborator_invited', 'Invite the first collaborator', TRUE),
    ('advanced_analytics', 'Access advanced product analytics', FALSE),
    ('automated_exports', 'Use automated exports', FALSE),
    ('enterprise_controls', 'Access enterprise administration', FALSE);

CREATE TABLE plan_features (
    plan_id BIGINT NOT NULL REFERENCES plans(plan_id),
    feature_id BIGINT NOT NULL REFERENCES features(feature_id),

    PRIMARY KEY (plan_id, feature_id)
);

INSERT INTO plan_features (plan_id, feature_id)
SELECT p.plan_id, f.feature_id
FROM plans p
CROSS JOIN features f
WHERE
    p.plan_code = 'business'
    OR (
        p.plan_code = 'pro'
        AND f.feature_code <> 'enterprise_controls'
    )
    OR (
        p.plan_code = 'trial'
        AND f.feature_code <> 'enterprise_controls'
    )
    OR (
        p.plan_code = 'free'
        AND f.feature_code IN (
            'project_created',
            'report_generated',
            'collaborator_invited'
        )
    );

-- ============================================================
-- 3. USERS AND ACCOUNTS
-- ============================================================

CREATE TABLE users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    email VARCHAR(254) NOT NULL UNIQUE,

    full_name VARCHAR(150) NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    referred_by BIGINT REFERENCES users(user_id),

    CONSTRAINT valid_email CHECK (
        email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'
    ),

    CONSTRAINT valid_referral CHECK (
        referred_by IS NULL OR referred_by <> user_id
    )
);

CREATE INDEX idx_users_created_at
ON users(created_at);

CREATE INDEX idx_users_referrer
ON users(referred_by)
WHERE referred_by IS NOT NULL;

CREATE TABLE workspaces (
    workspace_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    workspace_name VARCHAR(150) NOT NULL,

    owner_user_id BIGINT NOT NULL REFERENCES users(user_id),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX idx_workspaces_owner
ON workspaces(owner_user_id);

CREATE TABLE workspace_members (
    workspace_id BIGINT NOT NULL REFERENCES workspaces(workspace_id),

    user_id BIGINT NOT NULL REFERENCES users(user_id),

    role VARCHAR(30) NOT NULL
        CHECK (role IN ('owner', 'admin', 'member', 'viewer')),

    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (workspace_id, user_id)
);

-- ============================================================
-- 4. SUBSCRIPTIONS AND TRIALS
-- ============================================================

CREATE TABLE subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    workspace_id BIGINT NOT NULL REFERENCES workspaces(workspace_id),

    plan_id BIGINT NOT NULL REFERENCES plans(plan_id),

    status subscription_status NOT NULL,

    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    trial_ends_at TIMESTAMPTZ,

    current_period_start TIMESTAMPTZ,

    current_period_end TIMESTAMPTZ,

    cancelled_at TIMESTAMPTZ,

    version INTEGER NOT NULL DEFAULT 1
        CHECK (version > 0),

    CHECK (
        trial_ends_at IS NULL
        OR trial_ends_at > started_at
        OR status = 'expired'
    ),

    CHECK (
        current_period_end IS NULL
        OR current_period_start IS NULL
        OR current_period_end > current_period_start
    ),

    CHECK (
        status <> 'trialing'
        OR trial_ends_at IS NOT NULL
    )
);

-- Only one active subscription lifecycle per workspace.
CREATE UNIQUE INDEX uq_workspace_current_subscription
ON subscriptions(workspace_id)
WHERE status IN ('trialing', 'active');

CREATE INDEX idx_subscriptions_status
ON subscriptions(status, trial_ends_at);

CREATE TABLE subscription_history (
    history_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    subscription_id BIGINT NOT NULL
        REFERENCES subscriptions(subscription_id),

    previous_plan_id BIGINT REFERENCES plans(plan_id),

    new_plan_id BIGINT NOT NULL REFERENCES plans(plan_id),

    change_reason VARCHAR(100) NOT NULL,

    changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 5. PRODUCT ANALYTICS EVENTS
-- ============================================================

CREATE TABLE product_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    user_id BIGINT NOT NULL REFERENCES users(user_id),

    workspace_id BIGINT REFERENCES workspaces(workspace_id),

    event_name event_type NOT NULL,

    event_time TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    idempotency_key UUID UNIQUE,

    properties JSONB NOT NULL DEFAULT '{}'::JSONB,

    CHECK (jsonb_typeof(properties) = 'object')
);

CREATE INDEX idx_product_events_user_time
ON product_events(user_id, event_time DESC);

CREATE INDEX idx_product_events_name_time
ON product_events(event_name, event_time DESC);

CREATE INDEX idx_product_events_properties
ON product_events USING GIN(properties);

-- ============================================================
-- 6. ONBOARDING AND ACTIVATION
-- ============================================================

CREATE TABLE onboarding_progress (
    user_id BIGINT PRIMARY KEY REFERENCES users(user_id),

    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    completed_at TIMESTAMPTZ,

    project_created_at TIMESTAMPTZ,

    first_report_at TIMESTAMPTZ,

    first_invitation_at TIMESTAMPTZ,

    activated_at TIMESTAMPTZ,

    CHECK (
        completed_at IS NULL
        OR completed_at >= started_at
    ),

    CHECK (
        activated_at IS NULL
        OR (
            project_created_at IS NOT NULL
            AND first_report_at IS NOT NULL
            AND first_invitation_at IS NOT NULL
        )
    )
);

-- ============================================================
-- 7. FEATURE USAGE
-- ============================================================

CREATE TABLE feature_usage (
    usage_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    user_id BIGINT NOT NULL REFERENCES users(user_id),

    workspace_id BIGINT NOT NULL REFERENCES workspaces(workspace_id),

    feature_id BIGINT NOT NULL REFERENCES features(feature_id),

    usage_date DATE NOT NULL DEFAULT CURRENT_DATE,

    usage_count INTEGER NOT NULL DEFAULT 1
        CHECK (usage_count > 0),

    UNIQUE (
        user_id,
        workspace_id,
        feature_id,
        usage_date
    )
);

CREATE INDEX idx_feature_usage_workspace_date
ON feature_usage(workspace_id, usage_date DESC);

CREATE INDEX idx_feature_usage_feature
ON feature_usage(feature_id, usage_date DESC);

-- ============================================================
-- 8. REFERRALS
-- ============================================================

CREATE TABLE referrals (
    referral_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    referrer_user_id BIGINT NOT NULL REFERENCES users(user_id),

    referred_user_id BIGINT NOT NULL UNIQUE REFERENCES users(user_id),

    referral_code VARCHAR(50) NOT NULL,

    referral_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    converted_at TIMESTAMPTZ,

    reward_amount NUMERIC(12,2) NOT NULL DEFAULT 0
        CHECK (reward_amount >= 0),

    CHECK (referrer_user_id <> referred_user_id)
);

CREATE INDEX idx_referrals_referrer
ON referrals(referrer_user_id);

-- ============================================================
-- 9. PRODUCT EXPERIMENTS
-- ============================================================

CREATE TABLE experiments (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    experiment_name VARCHAR(150) NOT NULL UNIQUE,

    hypothesis TEXT NOT NULL,

    status experiment_status NOT NULL DEFAULT 'draft',

    allocation_percent NUMERIC(5,2) NOT NULL DEFAULT 50
        CHECK (allocation_percent > 0 AND allocation_percent <= 100),

    started_at TIMESTAMPTZ,

    ended_at TIMESTAMPTZ
);

CREATE TABLE experiment_assignments (
    experiment_id BIGINT NOT NULL
        REFERENCES experiments(experiment_id),

    user_id BIGINT NOT NULL REFERENCES users(user_id),

    variant VARCHAR(30) NOT NULL
        CHECK (variant IN ('control', 'treatment')),

    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (experiment_id, user_id)
);

CREATE INDEX idx_experiment_assignments_variant
ON experiment_assignments(experiment_id, variant);

-- ============================================================
-- 10. EVENT RECORDING FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION record_product_event(
    p_user_id BIGINT,
    p_workspace_id BIGINT,
    p_event_name event_type,
    p_properties JSONB DEFAULT '{}'::JSONB,
    p_idempotency_key UUID DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_event_id BIGINT;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM users
        WHERE user_id = p_user_id
          AND is_active = TRUE
    ) THEN
        RAISE EXCEPTION 'Active user does not exist';
    END IF;

    IF p_workspace_id IS NOT NULL AND NOT EXISTS (
        SELECT 1
        FROM workspace_members
        WHERE workspace_id = p_workspace_id
          AND user_id = p_user_id
    ) THEN
        RAISE EXCEPTION 'User is not a workspace member';
    END IF;

    INSERT INTO product_events (
        user_id,
        workspace_id,
        event_name,
        properties,
        idempotency_key
    )
    VALUES (
        p_user_id,
        p_workspace_id,
        p_event_name,
        COALESCE(p_properties, '{}'::JSONB),
        p_idempotency_key
    )
    ON CONFLICT (idempotency_key)
    DO NOTHING
    RETURNING event_id INTO v_event_id;

    RETURN v_event_id;
END;
$$;

-- ============================================================
-- 11. ACTIVATION FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION evaluate_activation(
    p_user_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
DECLARE
    v_progress onboarding_progress%ROWTYPE;
BEGIN
    SELECT *
    INTO v_progress
    FROM onboarding_progress
    WHERE user_id = p_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Onboarding record not found';
    END IF;

    IF
        v_progress.project_created_at IS NOT NULL
        AND v_progress.first_report_at IS NOT NULL
        AND v_progress.first_invitation_at IS NOT NULL
    THEN
        IF v_progress.activated_at IS NULL THEN
            UPDATE onboarding_progress
            SET activated_at = NOW()
            WHERE user_id = p_user_id;

            PERFORM record_product_event(
                p_user_id,
                NULL,
                'activation',
                '{"milestone":"core_value"}'::JSONB
            );
        END IF;

        RETURN TRUE;
    END IF;

    RETURN FALSE;
END;
$$;

-- ============================================================
-- 12. SUBSCRIPTION TRANSITION TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION validate_subscription_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_price NUMERIC(12,2);
    v_new_price NUMERIC(12,2);
BEGIN
    IF TG_OP = 'UPDATE' THEN

        IF OLD.status IN ('cancelled', 'expired')
           AND NEW.status <> OLD.status
        THEN
            RAISE EXCEPTION
                'Terminal subscription state cannot be reversed';
        END IF;

        IF NEW.version <> OLD.version + 1 THEN
            RAISE EXCEPTION
                'Subscription version must increase by one';
        END IF;

        IF NEW.started_at <> OLD.started_at THEN
            RAISE EXCEPTION
                'Subscription start time is immutable';
        END IF;

        SELECT monthly_price
        INTO v_old_price
        FROM plans
        WHERE plan_id = OLD.plan_id;

        SELECT monthly_price
        INTO v_new_price
        FROM plans
        WHERE plan_id = NEW.plan_id;

        INSERT INTO subscription_history (
            subscription_id,
            previous_plan_id,
            new_plan_id,
            change_reason
        )
        VALUES (
            OLD.subscription_id,
            OLD.plan_id,
            NEW.plan_id,
            CASE
                WHEN NEW.status = 'cancelled' THEN 'cancellation'
                WHEN NEW.status = 'expired' THEN 'trial_expiration'
                WHEN v_new_price > v_old_price THEN 'upgrade'
                WHEN v_new_price < v_old_price THEN 'downgrade'
                ELSE 'subscription_update'
            END
        );
    END IF;

    IF NEW.status = 'trialing' AND NEW.trial_ends_at <= NOW() THEN
        RAISE EXCEPTION 'Trial expiration must be processed';
    END IF;

    IF NEW.status = 'cancelled' AND NEW.cancelled_at IS NULL THEN
        NEW.cancelled_at := NOW();
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_subscription_transition
BEFORE UPDATE ON subscriptions
FOR EACH ROW
EXECUTE FUNCTION validate_subscription_transition();

-- ============================================================
-- 13. TRIAL EXPIRATION PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE process_expired_trials()
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    UPDATE subscriptions
    SET
        status = 'expired',
        version = version + 1
    WHERE status = 'trialing'
      AND trial_ends_at <= NOW();

    GET DIAGNOSTICS v_count = ROW_COUNT;

    RAISE NOTICE 'Expired subscriptions processed: %', v_count;
END;
$$;

-- ============================================================
-- 14. SELF-SERVICE UPGRADE PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE upgrade_workspace(
    p_workspace_id BIGINT,
    p_target_plan plan_type
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_subscription subscriptions%ROWTYPE;
    v_target_plan_id BIGINT;
    v_activation_count INTEGER;
BEGIN
    IF p_target_plan NOT IN ('pro', 'business') THEN
        RAISE EXCEPTION 'Upgrade target must be a paid plan';
    END IF;

    SELECT *
    INTO v_subscription
    FROM subscriptions
    WHERE workspace_id = p_workspace_id
      AND status IN ('trialing', 'active')
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No current subscription found';
    END IF;

    SELECT COUNT(*)
    INTO v_activation_count
    FROM onboarding_progress op
    JOIN workspace_members wm
      ON wm.user_id = op.user_id
    WHERE wm.workspace_id = p_workspace_id
      AND op.activated_at IS NOT NULL;

    IF v_activation_count = 0 THEN
        RAISE EXCEPTION
            'At least one activated workspace member is required';
    END IF;

    SELECT plan_id
    INTO v_target_plan_id
    FROM plans
    WHERE plan_code = p_target_plan;

    UPDATE subscriptions
    SET
        plan_id = v_target_plan_id,
        status = 'active',
        trial_ends_at = NULL,
        current_period_start = NOW(),
        current_period_end = NOW() + INTERVAL '1 month',
        version = version + 1
    WHERE subscription_id = v_subscription.subscription_id;

    PERFORM record_product_event(
        (
            SELECT owner_user_id
            FROM workspaces
            WHERE workspace_id = p_workspace_id
        ),
        p_workspace_id,
        'upgrade',
        jsonb_build_object(
            'target_plan', p_target_plan
        )
    );
END;
$$;

-- ============================================================
-- 15. WORKSPACE EXPANSION PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE evaluate_workspace_expansion(
    p_workspace_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_subscription subscriptions%ROWTYPE;
    v_usage BIGINT;
    v_business_plan_id BIGINT;
    v_owner BIGINT;
BEGIN
    SELECT *
    INTO v_subscription
    FROM subscriptions
    WHERE workspace_id = p_workspace_id
      AND status = 'active'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active subscription not found';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM plans
        WHERE plan_id = v_subscription.plan_id
          AND plan_code = 'pro'
    ) THEN
        RAISE NOTICE 'Expansion applies only to Pro workspaces';
        RETURN;
    END IF;

    SELECT COALESCE(SUM(usage_count), 0)
    INTO v_usage
    FROM feature_usage
    WHERE workspace_id = p_workspace_id
      AND usage_date >= CURRENT_DATE - 30;

    IF v_usage < 50 THEN
        RAISE NOTICE 'Expansion threshold not reached: %', v_usage;
        RETURN;
    END IF;

    SELECT plan_id
    INTO v_business_plan_id
    FROM plans
    WHERE plan_code = 'business';

    UPDATE subscriptions
    SET
        plan_id = v_business_plan_id,
        version = version + 1
    WHERE subscription_id = v_subscription.subscription_id;

    SELECT owner_user_id
    INTO v_owner
    FROM workspaces
    WHERE workspace_id = p_workspace_id;

    PERFORM record_product_event(
        v_owner,
        p_workspace_id,
        'expansion',
        jsonb_build_object(
            'usage_last_30_days', v_usage,
            'new_plan', 'business'
        )
    );
END;
$$;

-- ============================================================
-- 16. MERCHANT AND REVENUE REPORTING VIEW
-- ============================================================

CREATE VIEW subscription_revenue AS
SELECT
    s.subscription_id,
    s.workspace_id,
    p.plan_code,
    s.status,
    p.monthly_price,
    s.started_at,
    s.current_period_end
FROM subscriptions s
JOIN plans p
    ON p.plan_id = s.plan_id;

CREATE VIEW active_workspace_metrics AS
SELECT
    w.workspace_id,
    w.workspace_name,
    COUNT(DISTINCT wm.user_id) AS member_count,
    p.plan_code,
    p.monthly_price,
    s.status
FROM workspaces w
LEFT JOIN workspace_members wm
    ON wm.workspace_id = w.workspace_id
LEFT JOIN subscriptions s
    ON s.workspace_id = w.workspace_id
   AND s.status IN ('trialing', 'active')
LEFT JOIN plans p
    ON p.plan_id = s.plan_id
GROUP BY
    w.workspace_id,
    w.workspace_name,
    p.plan_code,
    p.monthly_price,
    s.status;

-- ============================================================
-- 17. GROWTH FUNNEL QUERY
-- ============================================================

CREATE OR REPLACE FUNCTION get_growth_funnel()
RETURNS TABLE (
    funnel_stage TEXT,
    user_count BIGINT
)
LANGUAGE SQL
STABLE
AS $$
    SELECT 'signups'::TEXT, COUNT(DISTINCT user_id)
    FROM product_events
    WHERE event_name = 'signup'

    UNION ALL

    SELECT 'onboarding_completed', COUNT(DISTINCT user_id)
    FROM product_events
    WHERE event_name = 'onboarding_completed'

    UNION ALL

    SELECT 'activated', COUNT(DISTINCT user_id)
    FROM product_events
    WHERE event_name = 'activation'

    UNION ALL

    SELECT 'paid_conversion', COUNT(DISTINCT user_id)
    FROM product_events
    WHERE event_name = 'upgrade';
$$;

-- ============================================================
-- 18. SAMPLE DATA
-- ============================================================

DO $$
DECLARE
    v_alice BIGINT;
    v_bob BIGINT;
    v_charlie BIGINT;

    v_workspace BIGINT;

    v_free_plan BIGINT;
    v_trial_plan BIGINT;
    v_pro_plan BIGINT;
    v_business_plan BIGINT;

    v_project BIGINT;
    v_report BIGINT;
    v_invite BIGINT;
    v_advanced BIGINT;

    v_subscription BIGINT;
BEGIN

    SELECT plan_id INTO v_free_plan
    FROM plans WHERE plan_code = 'free';

    SELECT plan_id INTO v_trial_plan
    FROM plans WHERE plan_code = 'trial';

    SELECT plan_id INTO v_pro_plan
    FROM plans WHERE plan_code = 'pro';

    SELECT plan_id INTO v_business_plan
    FROM plans WHERE plan_code = 'business';

    SELECT feature_id INTO v_project
    FROM features WHERE feature_code = 'project_created';

    SELECT feature_id INTO v_report
    FROM features WHERE feature_code = 'report_generated';

    SELECT feature_id INTO v_invite
    FROM features WHERE feature_code = 'collaborator_invited';

    SELECT feature_id INTO v_advanced
    FROM features WHERE feature_code = 'advanced_analytics';

    INSERT INTO users (email, full_name)
    VALUES ('alice@example.com', 'Alice Morgan')
    RETURNING user_id INTO v_alice;

    INSERT INTO users (email, full_name, referred_by)
    VALUES ('bob@example.com', 'Bob Taylor', v_alice)
    RETURNING user_id INTO v_bob;

    INSERT INTO users (email, full_name)
    VALUES ('charlie@example.com', 'Charlie Smith')
    RETURNING user_id INTO v_charlie;

    INSERT INTO workspaces (
        workspace_name,
        owner_user_id
    )
    VALUES (
        'Alice Product Workspace',
        v_alice
    )
    RETURNING workspace_id INTO v_workspace;

    INSERT INTO workspace_members (
        workspace_id,
        user_id,
        role
    )
    VALUES
        (v_workspace, v_alice, 'owner'),
        (v_workspace, v_bob, 'member');

    INSERT INTO subscriptions (
        workspace_id,
        plan_id,
        status,
        started_at,
        current_period_start,
        current_period_end
    )
    VALUES (
        v_workspace,
        v_pro_plan,
        'active',
        NOW() - INTERVAL '10 days',
        NOW(),
        NOW() + INTERVAL '1 month'
    )
    RETURNING subscription_id INTO v_subscription;

    INSERT INTO onboarding_progress (
        user_id,
        started_at,
        completed_at,
        project_created_at,
        first_report_at,
        first_invitation_at,
        activated_at
    )
    VALUES
    (
        v_alice,
        NOW() - INTERVAL '8 days',
        NOW() - INTERVAL '7 days',
        NOW() - INTERVAL '7 days',
        NOW() - INTERVAL '6 days',
        NOW() - INTERVAL '5 days',
        NOW() - INTERVAL '5 days'
    ),
    (
        v_bob,
        NOW() - INTERVAL '4 days',
        NOW() - INTERVAL '3 days',
        NOW() - INTERVAL '3 days',
        NOW() - INTERVAL '2 days',
        NOW() - INTERVAL '1 day',
        NOW() - INTERVAL '1 day'
    ),
    (
        v_charlie,
        NOW() - INTERVAL '2 days',
        NULL,
        NULL,
        NULL,
        NULL,
        NULL
    );

    INSERT INTO feature_usage (
        user_id,
        workspace_id,
        feature_id,
        usage_date,
        usage_count
    )
    VALUES
        (v_alice, v_workspace, v_project, CURRENT_DATE, 30),
        (v_alice, v_workspace, v_report, CURRENT_DATE, 15),
        (v_alice, v_workspace, v_advanced, CURRENT_DATE, 10);

    INSERT INTO referrals (
        referrer_user_id,
        referred_user_id,
        referral_code,
        reward_amount
    )
    VALUES (
        v_alice,
        v_bob,
        'ALICE-REF-2026',
        10
    );

    INSERT INTO experiments (
        experiment_name,
        hypothesis,
        status,
        allocation_percent,
        started_at
    )
    VALUES (
        'Simplified Onboarding',
        'Reducing onboarding steps improves activation.',
        'running',
        50,
        NOW()
    );

    INSERT INTO product_events (
        user_id,
        workspace_id,
        event_name,
        properties
    )
    VALUES
    (
        v_alice,
        v_workspace,
        'signup',
        '{"source":"organic"}'
    ),
    (
        v_alice,
        v_workspace,
        'onboarding_completed',
        '{"flow":"guided"}'
    ),
    (
        v_alice,
        v_workspace,
        'activation',
        '{"milestone":"core_value"}'
    ),
    (
        v_alice,
        v_workspace,
        'upgrade',
        '{"plan":"pro"}'
    ),
    (
        v_bob,
        v_workspace,
        'signup',
        '{"source":"referral"}'
    ),
    (
        v_bob,
        v_workspace,
        'activation',
        '{"milestone":"core_value"}'
    ),
    (
        v_charlie,
        NULL,
        'signup',
        '{"source":"organic","acquisition":"freemium"}'
    ),
    (
        v_alice,
        v_workspace,
        'expansion',
        '{"reason":"high_usage"}'
    );

    RAISE NOTICE
        'Sample records inserted: Alice %, Bob %, Charlie %, Workspace %',
        v_alice,
        v_bob,
        v_charlie,
        v_workspace;
END;
$$;

-- ============================================================
-- 19. RETRIEVAL AND VALIDATION QUERIES
-- ============================================================

-- Registered users and acquisition source.
SELECT
    u.user_id,
    u.full_name,
    u.email,
    u.created_at,
    r.referral_code
FROM users u
LEFT JOIN referrals r
    ON r.referred_user_id = u.user_id
ORDER BY u.created_at;

-- Current workspace subscriptions.
SELECT *
FROM active_workspace_metrics;

-- Check whether users have achieved activation.
SELECT
    u.full_name,
    op.activated_at,
    CASE
        WHEN op.activated_at IS NOT NULL THEN 'activated'
        ELSE 'not_activated'
    END AS activation_status
FROM users u
LEFT JOIN onboarding_progress op
    ON op.user_id = u.user_id;

-- Identify accounts without paid subscriptions.
SELECT
    w.workspace_id,
    w.workspace_name
FROM workspaces w
WHERE NOT EXISTS (
    SELECT 1
    FROM subscriptions s
    WHERE s.workspace_id = w.workspace_id
      AND s.status = 'active'
);

-- ============================================================
-- 20. ACTIVATION AND CONVERSION AGGREGATION
-- ============================================================

SELECT
    COUNT(*) AS total_users,
    COUNT(op.activated_at) AS activated_users,
    ROUND(
        100.0 * COUNT(op.activated_at) /
        NULLIF(COUNT(*), 0),
        2
    ) AS activation_rate_percentage
FROM users u
LEFT JOIN onboarding_progress op
    ON op.user_id = u.user_id;

SELECT
    p.plan_code,
    COUNT(*) AS active_subscriptions,
    SUM(p.monthly_price) AS monthly_recurring_revenue
FROM subscriptions s
JOIN plans p
    ON p.plan_id = s.plan_id
WHERE s.status = 'active'
GROUP BY p.plan_code
ORDER BY monthly_recurring_revenue DESC;

-- ============================================================
-- 21. USAGE-BASED EXPANSION ANALYSIS
-- ============================================================

SELECT
    w.workspace_id,
    w.workspace_name,
    COALESCE(SUM(fu.usage_count), 0) AS total_usage,
    CASE
        WHEN SUM(fu.usage_count) >= 50
        THEN 'expansion_eligible'
        ELSE 'below_threshold'
    END AS expansion_status
FROM workspaces w
LEFT JOIN feature_usage fu
    ON fu.workspace_id = w.workspace_id
   AND fu.usage_date >= CURRENT_DATE - 30
GROUP BY w.workspace_id, w.workspace_name;

-- ============================================================
-- 22. REFERRAL PERFORMANCE
-- ============================================================

SELECT
    u.full_name AS referrer,
    COUNT(r.referral_id) AS referrals,
    COUNT(r.converted_at) AS conversions,
    COALESCE(SUM(r.reward_amount), 0) AS reward_value
FROM users u
LEFT JOIN referrals r
    ON r.referrer_user_id = u.user_id
GROUP BY u.user_id, u.full_name
ORDER BY referrals DESC;

-- ============================================================
-- 23. FUNNEL REPORT
-- ============================================================

SELECT *
FROM get_growth_funnel();

-- ============================================================
-- 24. COHORT ANALYSIS
-- ============================================================

WITH user_cohorts AS (
    SELECT
        u.user_id,
        DATE_TRUNC('month', u.created_at) AS cohort_month,
        op.activated_at,
        s.status AS subscription_status
    FROM users u
    LEFT JOIN onboarding_progress op
        ON op.user_id = u.user_id
    LEFT JOIN workspaces w
        ON w.owner_user_id = u.user_id
    LEFT JOIN subscriptions s
        ON s.workspace_id = w.workspace_id
)
SELECT
    cohort_month,
    COUNT(*) AS acquired_users,
    COUNT(activated_at) AS activated_users,
    COUNT(*) FILTER (
        WHERE subscription_status = 'active'
    ) AS paying_users
FROM user_cohorts
GROUP BY cohort_month
ORDER BY cohort_month;

-- ============================================================
-- 25. EXPERIMENT PERFORMANCE
-- ============================================================

SELECT
    e.experiment_name,
    ea.variant,
    COUNT(DISTINCT ea.user_id) AS participants,
    COUNT(DISTINCT pe.user_id) FILTER (
        WHERE pe.event_name = 'activation'
    ) AS activated_participants,
    ROUND(
        100.0 *
        COUNT(DISTINCT ea.user_id) FILTER (
            WHERE pe.event_name = 'activation'
        ) /
        NULLIF(COUNT(DISTINCT ea.user_id), 0),
        2
    ) AS activation_percentage
FROM experiments e
JOIN experiment_assignments ea
    ON ea.experiment_id = e.experiment_id
LEFT JOIN product_events pe
    ON pe.user_id = ea.user_id
GROUP BY e.experiment_name, ea.variant;

-- ============================================================
-- 26. TRANSACTIONAL WORKFLOW EXAMPLE
-- ============================================================

-- The procedure call, history record, and event insertion
-- execute within the same transaction.

SAVEPOINT before_upgrade;

-- Example call:
-- CALL upgrade_workspace(1, 'business');

-- To reverse an unsuccessful demonstration:
-- ROLLBACK TO SAVEPOINT before_upgrade;

RELEASE SAVEPOINT before_upgrade;

-- ============================================================
-- 27. SECURITY AND PERFORMANCE NOTES
-- ============================================================

-- Production access should be restricted by application roles.
-- Avoid granting unrestricted access to subscription tables.
-- Use parameterized statements for application queries.
-- Partition product_events by event_time at high event volumes.
-- Retain raw event payloads only for the required retention period.
-- Enforce workspace authorization in every application query.
-- Use idempotency keys for retry-safe event ingestion.
-- Use optimistic version checks for concurrent subscription updates.

-- Example restricted reporting role:
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_roles
        WHERE rolname = 'growth_reporting'
    ) THEN
        CREATE ROLE growth_reporting NOLOGIN;
    END IF;
END;
$$;

GRANT USAGE ON SCHEMA product_growth TO growth_reporting;

GRANT SELECT ON
    plans,
    subscription_revenue,
    active_workspace_metrics,
    experiments
TO growth_reporting;

COMMIT;
