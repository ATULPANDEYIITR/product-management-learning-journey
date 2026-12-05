-- ============================================================
-- GROWTH PRODUCT MANAGEMENT DATABASE
-- PostgreSQL 15+
--
-- Domains:
-- Acquisition, activation, retention, referral loops,
-- monetization, experimentation, cohorts, and unit economics.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS growth;

SET search_path TO growth, public;

-- ------------------------------------------------------------
-- 1. PRODUCT AND ACQUISITION CHANNELS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL UNIQUE,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS acquisition_channels (
    channel_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    channel_name VARCHAR(40) NOT NULL UNIQUE,
    channel_type VARCHAR(30) NOT NULL,
    is_paid BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT valid_channel_type CHECK (
        channel_type IN (
            'organic',
            'paid',
            'referral',
            'content',
            'partnership'
        )
    )
);

-- ------------------------------------------------------------
-- 2. USERS AND ACQUISITION ATTRIBUTION
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    external_user_key VARCHAR(150) NOT NULL,
    channel_id SMALLINT NOT NULL
        REFERENCES acquisition_channels(channel_id),
    signup_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    activation_at TIMESTAMPTZ,
    lifecycle_status VARCHAR(20) NOT NULL DEFAULT 'acquired',
    country_code CHAR(2),
    referred_by BIGINT REFERENCES users(user_id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT unique_product_user UNIQUE (
        product_id,
        external_user_key
    ),

    CONSTRAINT valid_lifecycle_status CHECK (
        lifecycle_status IN (
            'acquired',
            'activated',
            'retained',
            'paying',
            'churned'
        )
    ),

    CONSTRAINT valid_activation_date CHECK (
        activation_at IS NULL OR activation_at >= signup_at
    ),

    CONSTRAINT no_self_referral CHECK (
        referred_by IS NULL OR referred_by <> user_id
    ),

    CONSTRAINT valid_country_code CHECK (
        country_code IS NULL OR country_code ~ '^[A-Z]{2}$'
    )
);

CREATE INDEX IF NOT EXISTS idx_users_product_signup
ON users(product_id, signup_at);

CREATE INDEX IF NOT EXISTS idx_users_channel_signup
ON users(channel_id, signup_at);

CREATE INDEX IF NOT EXISTS idx_users_referrer
ON users(referred_by)
WHERE referred_by IS NOT NULL;

-- ------------------------------------------------------------
-- 3. EVENT TRACKING
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS growth_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    event_type VARCHAR(40) NOT NULL,
    event_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    event_value NUMERIC(14,2) NOT NULL DEFAULT 0,
    properties JSONB NOT NULL DEFAULT '{}'::JSONB,

    CONSTRAINT valid_event_type CHECK (
        event_type IN (
            'signup',
            'activation',
            'session',
            'retention',
            'referral',
            'purchase',
            'subscription',
            'cancellation'
        )
    ),

    CONSTRAINT nonnegative_event_value CHECK (event_value >= 0),

    CONSTRAINT valid_event_properties CHECK (
        jsonb_typeof(properties) = 'object'
    )
);

CREATE INDEX IF NOT EXISTS idx_events_user_time
ON growth_events(user_id, event_timestamp DESC);

CREATE INDEX IF NOT EXISTS idx_events_type_time
ON growth_events(event_type, event_timestamp);

CREATE INDEX IF NOT EXISTS idx_events_properties
ON growth_events USING GIN(properties);

-- ------------------------------------------------------------
-- 4. ACQUISITION SPENDING
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS marketing_spend (
    spend_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    channel_id SMALLINT NOT NULL
        REFERENCES acquisition_channels(channel_id),
    spend_date DATE NOT NULL,
    campaign_name VARCHAR(150) NOT NULL,
    amount NUMERIC(14,2) NOT NULL,
    impressions BIGINT NOT NULL DEFAULT 0,
    clicks BIGINT NOT NULL DEFAULT 0,

    CONSTRAINT valid_spend CHECK (amount >= 0),
    CONSTRAINT valid_impressions CHECK (impressions >= 0),
    CONSTRAINT valid_clicks CHECK (
        clicks >= 0 AND clicks <= impressions
    )
);

CREATE INDEX IF NOT EXISTS idx_spend_product_date
ON marketing_spend(product_id, spend_date);

-- ------------------------------------------------------------
-- 5. REFERRAL GROWTH LOOPS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS referrals (
    referral_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    referrer_id BIGINT NOT NULL REFERENCES users(user_id),
    referred_user_id BIGINT NOT NULL REFERENCES users(user_id),
    referral_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    referral_status VARCHAR(20) NOT NULL DEFAULT 'pending',

    CONSTRAINT unique_referred_user UNIQUE (referred_user_id),
    CONSTRAINT no_referral_to_self CHECK (
        referrer_id <> referred_user_id
    ),
    CONSTRAINT valid_referral_status CHECK (
        referral_status IN (
            'pending',
            'registered',
            'activated',
            'rewarded',
            'rejected'
        )
    )
);

CREATE INDEX IF NOT EXISTS idx_referrals_referrer
ON referrals(referrer_id);

-- ------------------------------------------------------------
-- 6. RETENTION OBSERVATIONS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS retention_observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    cohort_date DATE NOT NULL,
    retention_day INTEGER NOT NULL,
    observed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_retention_day CHECK (retention_day >= 0),

    CONSTRAINT unique_user_retention_day UNIQUE (
        user_id,
        retention_day
    )
);

CREATE INDEX IF NOT EXISTS idx_retention_cohort_day
ON retention_observations(cohort_date, retention_day);

-- ------------------------------------------------------------
-- 7. REVENUE AND SUBSCRIPTIONS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS transactions (
    transaction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    transaction_reference VARCHAR(120) NOT NULL UNIQUE,
    amount NUMERIC(14,2) NOT NULL,
    currency CHAR(3) NOT NULL DEFAULT 'INR',
    transaction_status VARCHAR(20) NOT NULL,
    transaction_timestamp TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT positive_transaction_amount CHECK (amount > 0),
    CONSTRAINT valid_currency CHECK (currency ~ '^[A-Z]{3}$'),
    CONSTRAINT valid_transaction_status CHECK (
        transaction_status IN (
            'pending',
            'completed',
            'failed',
            'refunded'
        )
    )
);

CREATE INDEX IF NOT EXISTS idx_transactions_user
ON transactions(user_id, transaction_timestamp DESC);

CREATE TABLE IF NOT EXISTS subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    plan_name VARCHAR(100) NOT NULL,
    monthly_price NUMERIC(12,2) NOT NULL,
    started_at TIMESTAMPTZ NOT NULL,
    cancelled_at TIMESTAMPTZ,
    subscription_status VARCHAR(20) NOT NULL,

    CONSTRAINT positive_subscription_price CHECK (
        monthly_price >= 0
    ),
    CONSTRAINT valid_subscription_period CHECK (
        cancelled_at IS NULL OR cancelled_at >= started_at
    ),
    CONSTRAINT valid_subscription_status CHECK (
        subscription_status IN (
            'trial',
            'active',
            'cancelled',
            'expired'
        )
    )
);

CREATE INDEX IF NOT EXISTS idx_subscriptions_active
ON subscriptions(product_id, subscription_status)
WHERE subscription_status = 'active';

-- ------------------------------------------------------------
-- 8. EXPERIMENTATION
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS experiments (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    experiment_name VARCHAR(150) NOT NULL,
    hypothesis TEXT NOT NULL,
    primary_metric VARCHAR(80) NOT NULL,
    experiment_status VARCHAR(20) NOT NULL DEFAULT 'running',
    start_date TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    end_date TIMESTAMPTZ,

    CONSTRAINT valid_experiment_status CHECK (
        experiment_status IN (
            'planned',
            'running',
            'completed',
            'stopped'
        )
    ),
    CONSTRAINT valid_experiment_dates CHECK (
        end_date IS NULL OR end_date >= start_date
    )
);

CREATE TABLE IF NOT EXISTS experiment_variants (
    variant_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    experiment_id BIGINT NOT NULL
        REFERENCES experiments(experiment_id),
    variant_name VARCHAR(80) NOT NULL,
    traffic_percentage NUMERIC(5,2) NOT NULL,
    CONSTRAINT unique_variant UNIQUE (
        experiment_id,
        variant_name
    ),
    CONSTRAINT valid_traffic CHECK (
        traffic_percentage > 0 AND traffic_percentage <= 100
    )
);

CREATE TABLE IF NOT EXISTS experiment_assignments (
    experiment_id BIGINT NOT NULL
        REFERENCES experiments(experiment_id),
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    variant_id BIGINT NOT NULL
        REFERENCES experiment_variants(variant_id),
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (experiment_id, user_id)
);

CREATE TABLE IF NOT EXISTS experiment_outcomes (
    outcome_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    experiment_id BIGINT NOT NULL,
    user_id BIGINT NOT NULL,
    converted BOOLEAN NOT NULL DEFAULT FALSE,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (experiment_id, user_id)
        REFERENCES experiment_assignments(experiment_id, user_id),

    CONSTRAINT unique_experiment_outcome UNIQUE (
        experiment_id,
        user_id
    )
);

-- ------------------------------------------------------------
-- 9. AUTOMATIC LIFECYCLE VALIDATION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_growth_event()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    actual_product_id BIGINT;
BEGIN
    SELECT product_id
    INTO actual_product_id
    FROM users
    WHERE user_id = NEW.user_id;

    IF actual_product_id IS NULL THEN
        RAISE EXCEPTION 'Unknown user ID: %', NEW.user_id;
    END IF;

    IF actual_product_id <> NEW.product_id THEN
        RAISE EXCEPTION
            'Event product does not match user product.';
    END IF;

    IF NEW.event_timestamp < (
        SELECT signup_at
        FROM users
        WHERE user_id = NEW.user_id
    ) THEN
        RAISE EXCEPTION
            'Growth event cannot precede user registration.';
    END IF;

    IF NEW.event_type = 'activation' THEN
        UPDATE users
        SET activation_at = COALESCE(activation_at, NEW.event_timestamp),
            lifecycle_status = 'activated'
        WHERE user_id = NEW.user_id;
    END IF;

    IF NEW.event_type = 'purchase' AND NEW.event_value > 0 THEN
        UPDATE users
        SET lifecycle_status = 'paying'
        WHERE user_id = NEW.user_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_growth_event ON growth_events;

CREATE TRIGGER trg_validate_growth_event
BEFORE INSERT ON growth_events
FOR EACH ROW
EXECUTE FUNCTION validate_growth_event();

-- ------------------------------------------------------------
-- 10. BUSINESS METRICS FUNCTIONS
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION growth.activation_rate(
    p_product_id BIGINT
)
RETURNS NUMERIC
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(
        COUNT(*) FILTER (WHERE activation_at IS NOT NULL)::NUMERIC
        / NULLIF(COUNT(*), 0),
        0
    )
    FROM growth.users
    WHERE product_id = p_product_id;
$$;

CREATE OR REPLACE FUNCTION growth.calculate_ltv(
    p_monthly_revenue NUMERIC,
    p_monthly_churn NUMERIC,
    p_gross_margin NUMERIC
)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_monthly_revenue IS NULL OR p_monthly_revenue < 0 THEN
        RAISE EXCEPTION 'Monthly revenue must be non-negative.';
    END IF;

    IF p_monthly_churn IS NULL
       OR p_monthly_churn <= 0
       OR p_monthly_churn > 1 THEN
        RAISE EXCEPTION 'Monthly churn must be in (0, 1].';
    END IF;

    IF p_gross_margin IS NULL
       OR p_gross_margin < 0
       OR p_gross_margin > 1 THEN
        RAISE EXCEPTION 'Gross margin must be in [0, 1].';
    END IF;

    RETURN p_monthly_revenue * p_gross_margin / p_monthly_churn;
END;
$$;

-- ------------------------------------------------------------
-- 11. GROWTH FUNNEL VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW growth.product_funnel AS
SELECT
    p.product_id,
    p.product_name,
    COUNT(u.user_id) AS acquired_users,
    COUNT(u.user_id) FILTER (
        WHERE u.activation_at IS NOT NULL
    ) AS activated_users,
    COUNT(u.user_id) FILTER (
        WHERE EXISTS (
            SELECT 1
            FROM transactions t
            WHERE t.user_id = u.user_id
              AND t.transaction_status = 'completed'
        )
    ) AS paying_users,
    ROUND(
        COUNT(u.user_id) FILTER (
            WHERE u.activation_at IS NOT NULL
        )::NUMERIC / NULLIF(COUNT(u.user_id), 0),
        4
    ) AS activation_rate
FROM products p
LEFT JOIN users u ON u.product_id = p.product_id
GROUP BY p.product_id, p.product_name;

-- ------------------------------------------------------------
-- 12. COHORT RETENTION VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW growth.cohort_retention AS
SELECT
    cohort_date,
    retention_day,
    COUNT(*) AS retained_users,
    ROUND(
        COUNT(*)::NUMERIC /
        NULLIF((
            SELECT COUNT(*)
            FROM users u
            WHERE u.signup_at::DATE = r.cohort_date
        ), 0),
        4
    ) AS retention_rate
FROM retention_observations r
GROUP BY cohort_date, retention_day;

-- ------------------------------------------------------------
-- 13. ACQUISITION PERFORMANCE VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW growth.channel_performance AS
WITH acquisitions AS (
    SELECT
        product_id,
        channel_id,
        COUNT(*) AS acquired_users
    FROM users
    GROUP BY product_id, channel_id
),
spending AS (
    SELECT
        product_id,
        channel_id,
        SUM(amount) AS total_spend
    FROM marketing_spend
    GROUP BY product_id, channel_id
)
SELECT
    c.channel_name,
    a.product_id,
    COALESCE(a.acquired_users, 0) AS acquired_users,
    COALESCE(s.total_spend, 0) AS total_spend,
    ROUND(
        COALESCE(s.total_spend, 0) /
        NULLIF(a.acquired_users, 0),
        2
    ) AS customer_acquisition_cost
FROM acquisition_channels c
LEFT JOIN acquisitions a ON a.channel_id = c.channel_id
LEFT JOIN spending s
    ON s.channel_id = c.channel_id
   AND s.product_id = a.product_id;

-- ------------------------------------------------------------
-- 14. EXPERIMENT EVALUATION
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW growth.experiment_performance AS
SELECT
    e.experiment_id,
    e.experiment_name,
    v.variant_name,
    COUNT(a.user_id) AS participants,
    COUNT(o.outcome_id) FILTER (
        WHERE o.converted
    ) AS conversions,
    ROUND(
        COUNT(o.outcome_id) FILTER (
            WHERE o.converted
        )::NUMERIC / NULLIF(COUNT(a.user_id), 0),
        4
    ) AS conversion_rate
FROM experiments e
JOIN experiment_variants v
    ON v.experiment_id = e.experiment_id
LEFT JOIN experiment_assignments a
    ON a.variant_id = v.variant_id
LEFT JOIN experiment_outcomes o
    ON o.experiment_id = a.experiment_id
   AND o.user_id = a.user_id
GROUP BY
    e.experiment_id,
    e.experiment_name,
    v.variant_id,
    v.variant_name;

-- ------------------------------------------------------------
-- 15. SAMPLE DATA
-- ------------------------------------------------------------

INSERT INTO products(product_name, description)
VALUES (
    'Growth Analytics Platform',
    'Product analytics and growth management demonstration.'
)
ON CONFLICT (product_name) DO NOTHING;

INSERT INTO acquisition_channels(
    channel_name, channel_type, is_paid
)
VALUES
    ('Organic', 'organic', FALSE),
    ('Paid', 'paid', TRUE),
    ('Referral', 'referral', FALSE),
    ('Content', 'content', FALSE),
    ('Partnership', 'partnership', TRUE)
ON CONFLICT (channel_name) DO NOTHING;

-- Sample users with different lifecycle states.
INSERT INTO users(
    product_id,
    external_user_key,
    channel_id,
    signup_at,
    activation_at,
    lifecycle_status,
    country_code
)
SELECT
    p.product_id,
    sample.external_key,
    c.channel_id,
    CURRENT_TIMESTAMP - INTERVAL '35 days',
    CASE
        WHEN sample.state <> 'acquired'
        THEN CURRENT_TIMESTAMP - INTERVAL '34 days'
        ELSE NULL
    END,
    sample.state,
    'IN'
FROM products p
CROSS JOIN (
    VALUES
        ('USER-001', 'paying', 'Organic'),
        ('USER-002', 'activated', 'Paid'),
        ('USER-003', 'retained', 'Referral'),
        ('USER-004', 'acquired', 'Content'),
        ('USER-005', 'churned', 'Partnership'),
        ('USER-006', 'activated', 'Organic'),
        ('USER-007', 'paying', 'Paid'),
        ('USER-008', 'retained', 'Content')
) AS sample(external_key, state, channel)
JOIN acquisition_channels c
    ON c.channel_name = sample.channel
ON CONFLICT (product_id, external_user_key) DO NOTHING;

-- Referral relationships.
INSERT INTO referrals(
    product_id,
    referrer_id,
    referred_user_id,
    referral_status
)
SELECT
    p.product_id,
    referrer.user_id,
    referred.user_id,
    'activated'
FROM products p
JOIN users referrer
    ON referrer.product_id = p.product_id
   AND referrer.external_user_key = 'USER-001'
JOIN users referred
    ON referred.product_id = p.product_id
   AND referred.external_user_key = 'USER-003'
ON CONFLICT (referred_user_id) DO NOTHING;

-- Marketing campaigns.
INSERT INTO marketing_spend(
    product_id,
    channel_id,
    spend_date,
    campaign_name,
    amount,
    impressions,
    clicks
)
SELECT
    p.product_id,
    c.channel_id,
    CURRENT_DATE - 30,
    'December growth campaign',
    sample.amount,
    sample.impressions,
    sample.clicks
FROM products p
CROSS JOIN (
    VALUES
        ('Organic', 500::NUMERIC, 10000::BIGINT, 500::BIGINT),
        ('Paid', 12000::NUMERIC, 50000::BIGINT, 2500::BIGINT),
        ('Referral', 1000::NUMERIC, 5000::BIGINT, 700::BIGINT),
        ('Content', 3000::NUMERIC, 15000::BIGINT, 900::BIGINT),
        ('Partnership', 5000::NUMERIC, 20000::BIGINT, 1000::BIGINT)
) AS sample(channel, amount, impressions, clicks)
JOIN acquisition_channels c
    ON c.channel_name = sample.channel;

-- Successful transactions.
INSERT INTO transactions(
    product_id,
    user_id,
    transaction_reference,
    amount,
    currency,
    transaction_status
)
SELECT
    u.product_id,
    u.user_id,
    'TX-' || u.external_user_key,
    499,
    'INR',
    'completed'
FROM users u
WHERE u.external_user_key IN ('USER-001', 'USER-007')
ON CONFLICT (transaction_reference) DO NOTHING;

-- Retention observations.
INSERT INTO retention_observations(
    user_id,
    cohort_date,
    retention_day
)
SELECT
    user_id,
    signup_at::DATE,
    day
FROM users
CROSS JOIN (VALUES (1), (7), (30)) AS days(day)
WHERE external_user_key IN (
    'USER-001',
    'USER-002',
    'USER-003',
    'USER-006',
    'USER-007',
    'USER-008'
)
ON CONFLICT (user_id, retention_day) DO NOTHING;

-- Sample subscription.
INSERT INTO subscriptions(
    product_id,
    user_id,
    plan_name,
    monthly_price,
    started_at,
    subscription_status
)
SELECT
    product_id,
    user_id,
    'Professional',
    499,
    CURRENT_TIMESTAMP - INTERVAL '20 days',
    'active'
FROM users
WHERE external_user_key = 'USER-001'
ON CONFLICT DO NOTHING;

-- ------------------------------------------------------------
-- 16. EXPERIMENT RECORDS
-- ------------------------------------------------------------

INSERT INTO experiments(
    product_id,
    experiment_name,
    hypothesis,
    primary_metric
)
SELECT
    product_id,
    'Onboarding Optimization',
    'Reducing onboarding steps improves activation.',
    'activation_rate'
FROM products
WHERE product_name = 'Growth Analytics Platform'
ON CONFLICT DO NOTHING;

INSERT INTO experiment_variants(
    experiment_id,
    variant_name,
    traffic_percentage
)
SELECT experiment_id, 'control', 50
FROM experiments
WHERE experiment_name = 'Onboarding Optimization'
AND NOT EXISTS (
    SELECT 1
    FROM experiment_variants v
    WHERE v.experiment_id = experiments.experiment_id
      AND v.variant_name = 'control'
);

INSERT INTO experiment_variants(
    experiment_id,
    variant_name,
    traffic_percentage
)
SELECT experiment_id, 'variant', 50
FROM experiments
WHERE experiment_name = 'Onboarding Optimization'
AND NOT EXISTS (
    SELECT 1
    FROM experiment_variants v
    WHERE v.experiment_id = experiments.experiment_id
      AND v.variant_name = 'variant'
);

INSERT INTO experiment_assignments(
    experiment_id,
    user_id,
    variant_id
)
SELECT
    e.experiment_id,
    u.user_id,
    v.variant_id
FROM experiments e
CROSS JOIN users u
JOIN experiment_variants v
    ON v.experiment_id = e.experiment_id
   AND v.variant_name = CASE
       WHEN u.external_user_key IN (
           'USER-001', 'USER-002', 'USER-003', 'USER-004'
       ) THEN 'control'
       ELSE 'variant'
   END
WHERE e.experiment_name = 'Onboarding Optimization'
ON CONFLICT (experiment_id, user_id) DO NOTHING;

INSERT INTO experiment_outcomes(
    experiment_id,
    user_id,
    converted
)
SELECT
    a.experiment_id,
    a.user_id,
    u.activation_at IS NOT NULL
FROM experiment_assignments a
JOIN users u ON u.user_id = a.user_id
ON CONFLICT (experiment_id, user_id) DO NOTHING;

-- ------------------------------------------------------------
-- 17. REPORTING AND EVALUATION QUERIES
-- ------------------------------------------------------------

-- A. Acquisition, activation, and monetization funnel.
SELECT *
FROM product_funnel;

-- B. Activation rate using a reusable function.
SELECT
    product_id,
    growth.activation_rate(product_id) AS activation_rate
FROM products;

-- C. Acquisition cost by channel.
SELECT *
FROM channel_performance
ORDER BY customer_acquisition_cost DESC NULLS LAST;

-- D. Revenue by acquisition channel.
SELECT
    c.channel_name,
    COUNT(DISTINCT t.user_id) AS paying_users,
    SUM(t.amount) AS total_revenue
FROM transactions t
JOIN users u ON u.user_id = t.user_id
JOIN acquisition_channels c ON c.channel_id = u.channel_id
WHERE t.transaction_status = 'completed'
GROUP BY c.channel_name
ORDER BY total_revenue DESC;

-- E. Retention cohorts.
SELECT *
FROM cohort_retention
ORDER BY cohort_date, retention_day;

-- F. Referral loop performance.
SELECT
    u.external_user_key,
    COUNT(r.referral_id) AS invitations,
    COUNT(r.referral_id) FILTER (
        WHERE r.referral_status IN ('activated', 'rewarded')
    ) AS successful_referrals
FROM users u
LEFT JOIN referrals r ON r.referrer_id = u.user_id
GROUP BY u.user_id, u.external_user_key
ORDER BY invitations DESC;

-- G. Experiment conversion rates.
SELECT *
FROM experiment_performance
ORDER BY experiment_id, variant_name;

-- H. Subscription revenue.
SELECT
    plan_name,
    COUNT(*) FILTER (
        WHERE subscription_status = 'active'
    ) AS active_subscriptions,
    SUM(monthly_price) FILTER (
        WHERE subscription_status = 'active'
    ) AS monthly_recurring_revenue
FROM subscriptions
GROUP BY plan_name;

-- I. LTV calculation.
SELECT growth.calculate_ltv(
    499,
    0.05,
    0.80
) AS estimated_ltv;

-- J. Event activity by type.
SELECT
    event_type,
    COUNT(*) AS event_count,
    SUM(event_value) AS event_value
FROM growth_events
GROUP BY event_type
ORDER BY event_count DESC;

-- K. CTE-based conversion analysis.
WITH funnel AS (
    SELECT
        product_id,
        COUNT(*) AS acquired,
        COUNT(*) FILTER (
            WHERE activation_at IS NOT NULL
        ) AS activated
    FROM users
    GROUP BY product_id
)
SELECT
    product_id,
    acquired,
    activated,
    ROUND(
        activated::NUMERIC / NULLIF(acquired, 0),
        4
    ) AS activation_conversion
FROM funnel;

-- ------------------------------------------------------------
-- 18. TRANSACTIONAL WORKFLOW EXAMPLE
-- ------------------------------------------------------------

-- Demonstrates atomic recording of an activation event.
-- Both the event insertion and lifecycle update succeed together,
-- or the transaction is rolled back.

DO $$
DECLARE
    selected_user BIGINT;
    selected_product BIGINT;
BEGIN
    SELECT user_id, product_id
    INTO selected_user, selected_product
    FROM users
    WHERE external_user_key = 'USER-004'
    FOR UPDATE;

    IF selected_user IS NOT NULL THEN
        INSERT INTO growth_events(
            product_id,
            user_id,
            event_type,
            event_timestamp,
            properties
        )
        VALUES (
            selected_product,
            selected_user,
            'activation',
            GREATEST(CURRENT_TIMESTAMP, (
                SELECT signup_at
                FROM users
                WHERE user_id = selected_user
            )),
            '{"source":"onboarding_workflow"}'::JSONB
        );
    END IF;
END;
$$;

COMMIT;

-- ------------------------------------------------------------
-- 19. OPERATIONAL QUERIES
-- ------------------------------------------------------------

-- Users without activation.
SELECT
    user_id,
    external_user_key,
    signup_at,
    lifecycle_status
FROM users
WHERE activation_at IS NULL;

-- Churned users.
SELECT
    user_id,
    external_user_key,
    lifecycle_status
FROM users
WHERE lifecycle_status = 'churned';

-- Growth event volume.
SELECT
    DATE_TRUNC('day', event_timestamp) AS event_day,
    COUNT(*) AS daily_events
FROM growth_events
GROUP BY DATE_TRUNC('day', event_timestamp)
ORDER BY event_day;

-- Product-level acquisition and revenue report.
SELECT
    p.product_name,
    COUNT(DISTINCT u.user_id) AS acquired_users,
    COALESCE(SUM(t.amount) FILTER (
        WHERE t.transaction_status = 'completed'
    ), 0) AS revenue
FROM products p
LEFT JOIN users u ON u.product_id = p.product_id
LEFT JOIN transactions t ON t.user_id = u.user_id
GROUP BY p.product_id, p.product_name;

-- ============================================================
-- END OF GROWTH PRODUCT MANAGEMENT DATABASE
-- ============================================================
