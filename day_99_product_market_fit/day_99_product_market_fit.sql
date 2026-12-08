-- ============================================================
-- PRODUCT-MARKET FIT MEASUREMENT AND VALIDATION DATABASE
-- PostgreSQL 15+
--
-- Domain:
-- Customers
-- Products
-- Customer acquisition
-- Usage events
-- Sean Ellis surveys
-- Cohort retention
-- Qualitative signals
-- Revenue
-- PMF evaluation policies
-- PMF evaluation reports
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS pmf;

SET search_path TO pmf, public;

-- ------------------------------------------------------------
-- ENUMERATED DOMAIN TYPES
-- ------------------------------------------------------------

CREATE TYPE acquisition_channel AS ENUM (
    'organic',
    'referral',
    'word_of_mouth',
    'paid',
    'sales',
    'partnership'
);

CREATE TYPE survey_answer AS ENUM (
    'very_disappointed',
    'somewhat_disappointed',
    'not_disappointed',
    'not_applicable'
);

CREATE TYPE qualitative_signal_type AS ENUM (
    'retention',
    'referral',
    'willingness_to_pay',
    'workflow_dependency',
    'customer_urgency',
    'competitor_replacement',
    'feature_usage'
);

CREATE TYPE evaluation_status AS ENUM (
    'pass',
    'fail',
    'insufficient_evidence'
);

CREATE TYPE pmf_classification AS ENUM (
    'strong_pmf_evidence',
    'emerging_pmf_evidence',
    'pmf_not_validated'
);

-- ------------------------------------------------------------
-- PRODUCT AND CUSTOMER MANAGEMENT
-- ------------------------------------------------------------

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL,
    product_category VARCHAR(100) NOT NULL,
    launch_date DATE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT uq_product_name UNIQUE (product_name)
);

CREATE TABLE customers (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    external_customer_id VARCHAR(100) NOT NULL UNIQUE,
    signup_date DATE NOT NULL,
    acquisition_source acquisition_channel NOT NULL,
    referred_by BIGINT REFERENCES customers(customer_id),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE customer_subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customers(customer_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    monthly_revenue NUMERIC(14,2) NOT NULL DEFAULT 0,
    currency CHAR(3) NOT NULL DEFAULT 'INR',
    subscription_start DATE NOT NULL,
    subscription_end DATE,
    is_current BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT ck_revenue_nonnegative
        CHECK (monthly_revenue >= 0),

    CONSTRAINT ck_subscription_dates
        CHECK (
            subscription_end IS NULL OR
            subscription_end >= subscription_start
        )
);

CREATE UNIQUE INDEX uq_current_customer_product
ON customer_subscriptions(customer_id, product_id)
WHERE is_current = TRUE;

CREATE INDEX idx_customers_signup_date
ON customers(signup_date);

CREATE INDEX idx_customers_acquisition
ON customers(acquisition_source);

CREATE INDEX idx_subscriptions_customer
ON customer_subscriptions(customer_id);

-- ------------------------------------------------------------
-- PRODUCT USAGE AND BEHAVIORAL ANALYTICS
-- ------------------------------------------------------------

CREATE TABLE usage_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customers(customer_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    event_name VARCHAR(150) NOT NULL,
    event_timestamp TIMESTAMPTZ NOT NULL,
    event_properties JSONB NOT NULL DEFAULT '{}'::JSONB,

    CONSTRAINT ck_event_name
        CHECK (LENGTH(TRIM(event_name)) > 0)
);

CREATE INDEX idx_usage_customer_timestamp
ON usage_events(customer_id, event_timestamp);

CREATE INDEX idx_usage_product_timestamp
ON usage_events(product_id, event_timestamp);

CREATE INDEX idx_usage_event_name
ON usage_events(event_name);

CREATE INDEX idx_usage_properties
ON usage_events USING GIN(event_properties);

-- ------------------------------------------------------------
-- SEAN ELLIS PRODUCT-MARKET FIT SURVEY
-- ------------------------------------------------------------

CREATE TABLE sean_ellis_surveys (
    response_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customers(customer_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    answer survey_answer NOT NULL,
    survey_date DATE NOT NULL DEFAULT CURRENT_DATE,
    survey_version VARCHAR(30) NOT NULL DEFAULT '1.0',

    CONSTRAINT uq_customer_product_survey_version
        UNIQUE(customer_id, product_id, survey_version)
);

CREATE INDEX idx_survey_product_answer
ON sean_ellis_surveys(product_id, answer);

CREATE INDEX idx_survey_date
ON sean_ellis_surveys(survey_date);

-- ------------------------------------------------------------
-- QUALITATIVE CUSTOMER EVIDENCE
-- ------------------------------------------------------------

CREATE TABLE qualitative_signals (
    signal_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customers(customer_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    signal_type qualitative_signal_type NOT NULL,
    strength SMALLINT NOT NULL,
    evidence TEXT NOT NULL,
    observed_date DATE NOT NULL DEFAULT CURRENT_DATE,
    verified BOOLEAN NOT NULL DEFAULT FALSE,

    CONSTRAINT ck_signal_strength
        CHECK (strength BETWEEN 1 AND 5),

    CONSTRAINT ck_signal_evidence
        CHECK (LENGTH(TRIM(evidence)) > 0)
);

CREATE INDEX idx_qualitative_product_type
ON qualitative_signals(product_id, signal_type);

-- ------------------------------------------------------------
-- PMF EVALUATION POLICY
-- ------------------------------------------------------------

CREATE TABLE evaluation_policies (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    policy_name VARCHAR(100) NOT NULL UNIQUE,
    minimum_ellis_percentage NUMERIC(5,2) NOT NULL DEFAULT 40,
    minimum_survey_sample INTEGER NOT NULL DEFAULT 40,
    minimum_retention_percentage NUMERIC(5,2) NOT NULL DEFAULT 40,
    minimum_organic_percentage NUMERIC(5,2) NOT NULL DEFAULT 20,
    minimum_qualitative_score NUMERIC(5,2) NOT NULL DEFAULT 60,
    active BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT ck_ellis_threshold
        CHECK (minimum_ellis_percentage BETWEEN 0 AND 100),

    CONSTRAINT ck_sample_size
        CHECK (minimum_survey_sample > 0),

    CONSTRAINT ck_retention_threshold
        CHECK (minimum_retention_percentage BETWEEN 0 AND 100),

    CONSTRAINT ck_organic_threshold
        CHECK (minimum_organic_percentage BETWEEN 0 AND 100),

    CONSTRAINT ck_qualitative_threshold
        CHECK (minimum_qualitative_score BETWEEN 0 AND 100)
);

CREATE UNIQUE INDEX uq_active_evaluation_policy
ON evaluation_policies(active)
WHERE active = TRUE;

-- ------------------------------------------------------------
-- PMF EVALUATION HISTORY
-- ------------------------------------------------------------

CREATE TABLE pmf_evaluations (
    evaluation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    policy_id BIGINT NOT NULL REFERENCES evaluation_policies(policy_id),
    evaluation_date DATE NOT NULL DEFAULT CURRENT_DATE,
    cohort_start DATE NOT NULL,
    cohort_end DATE NOT NULL,
    activity_cutoff DATE NOT NULL,
    ellis_score NUMERIC(5,2) NOT NULL,
    survey_sample_size INTEGER NOT NULL,
    retention_rate NUMERIC(5,2) NOT NULL,
    organic_share NUMERIC(5,2) NOT NULL,
    qualitative_score NUMERIC(5,2) NOT NULL,
    monthly_revenue NUMERIC(14,2) NOT NULL,
    active_customers INTEGER NOT NULL,
    classification pmf_classification NOT NULL,
    indicators JSONB NOT NULL DEFAULT '{}'::JSONB,

    CONSTRAINT ck_evaluation_dates
        CHECK (cohort_end >= cohort_start),

    CONSTRAINT ck_ellis_score
        CHECK (ellis_score BETWEEN 0 AND 100),

    CONSTRAINT ck_survey_size
        CHECK (survey_sample_size >= 0),

    CONSTRAINT ck_retention_score
        CHECK (retention_rate BETWEEN 0 AND 100),

    CONSTRAINT ck_organic_score
        CHECK (organic_share BETWEEN 0 AND 100),

    CONSTRAINT ck_qualitative_score
        CHECK (qualitative_score BETWEEN 0 AND 100),

    CONSTRAINT ck_monthly_revenue
        CHECK (monthly_revenue >= 0),

    CONSTRAINT ck_active_customers
        CHECK (active_customers >= 0)
);

CREATE INDEX idx_pmf_evaluation_product_date
ON pmf_evaluations(product_id, evaluation_date DESC);

-- ------------------------------------------------------------
-- SAMPLE PRODUCT AND CUSTOMER DATA
-- ------------------------------------------------------------

INSERT INTO products (
    product_name,
    product_category,
    launch_date
)
VALUES (
    'Market Intelligence Platform',
    'B2B SaaS',
    '2026-01-01'
);

INSERT INTO customers (
    external_customer_id,
    signup_date,
    acquisition_source
)
VALUES
    ('C001', '2026-01-05', 'organic'),
    ('C002', '2026-01-10', 'paid'),
    ('C003', '2026-02-03', 'referral'),
    ('C004', '2026-02-15', 'paid'),
    ('C005', '2026-03-01', 'word_of_mouth'),
    ('C006', '2026-03-08', 'organic');

UPDATE customers
SET referred_by = (
    SELECT customer_id FROM customers
    WHERE external_customer_id = 'C001'
)
WHERE external_customer_id = 'C003';

INSERT INTO customer_subscriptions (
    customer_id,
    product_id,
    monthly_revenue,
    currency,
    subscription_start
)
SELECT
    c.customer_id,
    p.product_id,
    CASE c.external_customer_id
        WHEN 'C001' THEN 999
        WHEN 'C002' THEN 499
        WHEN 'C003' THEN 999
        WHEN 'C004' THEN 0
        WHEN 'C005' THEN 1499
        WHEN 'C006' THEN 999
    END,
    'INR',
    c.signup_date
FROM customers c
CROSS JOIN products p;

UPDATE customers
SET is_active = FALSE
WHERE external_customer_id = 'C004';

INSERT INTO usage_events (
    customer_id,
    product_id,
    event_name,
    event_timestamp,
    event_properties
)
SELECT
    c.customer_id,
    p.product_id,
    'core_action',
    v.event_timestamp,
    jsonb_build_object(
        'source', 'product_dashboard',
        'environment', 'production'
    )
FROM (
    VALUES
        ('C001', '2026-01-20 10:00:00+05:30'::timestamptz),
        ('C001', '2026-03-20 10:00:00+05:30'::timestamptz),
        ('C002', '2026-03-21 11:00:00+05:30'::timestamptz),
        ('C003', '2026-03-22 12:00:00+05:30'::timestamptz),
        ('C005', '2026-03-23 13:00:00+05:30'::timestamptz),
        ('C006', '2026-03-24 14:00:00+05:30'::timestamptz)
) AS v(external_id, event_timestamp)
JOIN customers c
    ON c.external_customer_id = v.external_id
CROSS JOIN products p;

INSERT INTO sean_ellis_surveys (
    customer_id,
    product_id,
    answer,
    survey_date
)
SELECT
    c.customer_id,
    p.product_id,
    v.answer::survey_answer,
    v.survey_date
FROM (
    VALUES
        ('C001', 'very_disappointed', '2026-03-01'::date),
        ('C002', 'very_disappointed', '2026-03-02'::date),
        ('C003', 'somewhat_disappointed', '2026-03-03'::date),
        ('C004', 'not_disappointed', '2026-03-04'::date),
        ('C005', 'very_disappointed', '2026-03-05'::date),
        ('C006', 'somewhat_disappointed', '2026-03-06'::date)
) AS v(external_id, answer, survey_date)
JOIN customers c
    ON c.external_customer_id = v.external_id
CROSS JOIN products p;

INSERT INTO qualitative_signals (
    customer_id,
    product_id,
    signal_type,
    strength,
    evidence,
    observed_date,
    verified
)
SELECT
    c.customer_id,
    p.product_id,
    v.signal_type::qualitative_signal_type,
    v.strength,
    v.evidence,
    v.observed_date,
    TRUE
FROM (
    VALUES
        (
            'C001', 'workflow_dependency', 5,
            'Customer depends on the product for daily operations.',
            '2026-03-10'::date
        ),
        (
            'C003', 'referral', 4,
            'Customer introduced multiple colleagues.',
            '2026-03-11'::date
        ),
        (
            'C005', 'willingness_to_pay', 5,
            'Customer accepted a higher subscription price.',
            '2026-03-12'::date
        ),
        (
            'C006', 'customer_urgency', 4,
            'Customer requested faster onboarding.',
            '2026-03-13'::date
        )
) AS v(
    external_id,
    signal_type,
    strength,
    evidence,
    observed_date
)
JOIN customers c
    ON c.external_customer_id = v.external_id
CROSS JOIN products p;

INSERT INTO evaluation_policies (
    policy_name,
    minimum_ellis_percentage,
    minimum_survey_sample,
    minimum_retention_percentage,
    minimum_organic_percentage,
    minimum_qualitative_score
)
VALUES (
    'Standard PMF Evaluation',
    40,
    40,
    40,
    20,
    60
);

-- ------------------------------------------------------------
-- RETRIEVAL VIEW: CUSTOMER ACQUISITION
-- ------------------------------------------------------------

CREATE VIEW v_acquisition_metrics AS
SELECT
    p.product_id,
    p.product_name,
    COUNT(c.customer_id) AS total_customers,
    COUNT(c.customer_id) FILTER (
        WHERE c.acquisition_source IN (
            'organic',
            'referral',
            'word_of_mouth'
        )
    ) AS organic_customers,
    ROUND(
        100.0 *
        COUNT(c.customer_id) FILTER (
            WHERE c.acquisition_source IN (
                'organic',
                'referral',
                'word_of_mouth'
            )
        ) /
        NULLIF(COUNT(c.customer_id), 0),
        2
    ) AS organic_percentage
FROM products p
LEFT JOIN customer_subscriptions s
    ON s.product_id = p.product_id
LEFT JOIN customers c
    ON c.customer_id = s.customer_id
GROUP BY p.product_id, p.product_name;

-- ------------------------------------------------------------
-- SEAN ELLIS METRIC
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_sean_ellis_score(
    p_product_id BIGINT
)
RETURNS TABLE (
    score NUMERIC,
    sample_size BIGINT,
    very_disappointed BIGINT
)
LANGUAGE SQL
STABLE
AS $$
    SELECT
        ROUND(
            100.0 *
            COUNT(*) FILTER (
                WHERE answer = 'very_disappointed'
            ) / NULLIF(COUNT(*), 0),
            2
        ),
        COUNT(*),
        COUNT(*) FILTER (
            WHERE answer = 'very_disappointed'
        )
    FROM sean_ellis_surveys
    WHERE product_id = p_product_id;
$$;

-- ------------------------------------------------------------
-- RETENTION ANALYSIS
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_cohort_retention(
    p_product_id BIGINT,
    p_cohort_month DATE,
    p_activity_month DATE
)
RETURNS TABLE (
    cohort_size BIGINT,
    retained_customers BIGINT,
    retention_percentage NUMERIC
)
LANGUAGE SQL
STABLE
AS $$
    WITH cohort AS (
        SELECT c.customer_id
        FROM customers c
        JOIN customer_subscriptions s
            ON s.customer_id = c.customer_id
        WHERE s.product_id = p_product_id
          AND DATE_TRUNC('month', c.signup_date) =
              DATE_TRUNC('month', p_cohort_month)
    ),
    retained AS (
        SELECT DISTINCT u.customer_id
        FROM usage_events u
        JOIN cohort c
            ON c.customer_id = u.customer_id
        WHERE u.product_id = p_product_id
          AND DATE_TRUNC('month', u.event_timestamp) =
              DATE_TRUNC('month', p_activity_month)
    )
    SELECT
        (SELECT COUNT(*) FROM cohort),
        (SELECT COUNT(*) FROM retained),
        ROUND(
            100.0 *
            (SELECT COUNT(*) FROM retained) /
            NULLIF((SELECT COUNT(*) FROM cohort), 0),
            2
        );
$$;

-- ------------------------------------------------------------
-- MULTI-COHORT RETENTION MATRIX
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_cohort_retention AS
WITH cohorts AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', signup_date)::date AS cohort_month
    FROM customers
),
activity AS (
    SELECT DISTINCT
        customer_id,
        DATE_TRUNC('month', event_timestamp)::date AS activity_month
    FROM usage_events
),
cohort_sizes AS (
    SELECT
        cohort_month,
        COUNT(*) AS cohort_size
    FROM cohorts
    GROUP BY cohort_month
),
retained AS (
    SELECT
        c.cohort_month,
        a.activity_month,
        (
            EXTRACT(YEAR FROM AGE(
                a.activity_month,
                c.cohort_month
            )) * 12
            +
            EXTRACT(MONTH FROM AGE(
                a.activity_month,
                c.cohort_month
            ))
        )::integer AS month_number,
        COUNT(DISTINCT c.customer_id) AS retained_customers
    FROM cohorts c
    JOIN activity a
        ON a.customer_id = c.customer_id
    WHERE a.activity_month >= c.cohort_month
    GROUP BY
        c.cohort_month,
        a.activity_month
)
SELECT
    r.cohort_month,
    r.activity_month,
    r.month_number,
    s.cohort_size,
    r.retained_customers,
    ROUND(
        100.0 * r.retained_customers /
        NULLIF(s.cohort_size, 0),
        2
    ) AS retention_percentage
FROM retained r
JOIN cohort_sizes s
    ON s.cohort_month = r.cohort_month;

-- ------------------------------------------------------------
-- QUALITATIVE EVIDENCE AGGREGATION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_qualitative_score(
    p_product_id BIGINT
)
RETURNS TABLE (
    average_strength NUMERIC,
    normalized_score NUMERIC,
    signal_count BIGINT
)
LANGUAGE SQL
STABLE
AS $$
    SELECT
        ROUND(AVG(strength), 2),
        ROUND(AVG(strength) * 20, 2),
        COUNT(*)
    FROM qualitative_signals
    WHERE product_id = p_product_id
      AND verified = TRUE;
$$;

-- ------------------------------------------------------------
-- REVENUE AND ACTIVE CUSTOMER REPORTING
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_customer_revenue AS
SELECT
    p.product_id,
    p.product_name,
    COUNT(DISTINCT c.customer_id) AS total_customers,
    COUNT(DISTINCT c.customer_id) FILTER (
        WHERE c.is_active
    ) AS active_customers,
    COALESCE(SUM(s.monthly_revenue), 0) AS monthly_revenue,
    COUNT(DISTINCT c.customer_id) FILTER (
        WHERE NOT c.is_active
    ) AS inactive_customers
FROM products p
LEFT JOIN customer_subscriptions s
    ON s.product_id = p.product_id
    AND s.is_current = TRUE
LEFT JOIN customers c
    ON c.customer_id = s.customer_id
GROUP BY p.product_id, p.product_name;

-- ------------------------------------------------------------
-- CENTRAL PMF EVALUATION FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_evaluate_pmf(
    p_product_id BIGINT,
    p_cohort_start DATE,
    p_cohort_end DATE,
    p_activity_cutoff DATE,
    p_policy_id BIGINT
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_ellis NUMERIC;
    v_sample BIGINT;
    v_retention NUMERIC;
    v_organic NUMERIC;
    v_qualitative NUMERIC;
    v_revenue NUMERIC;
    v_active INTEGER;

    v_ellis_pass BOOLEAN;
    v_retention_pass BOOLEAN;
    v_organic_pass BOOLEAN;
    v_qualitative_pass BOOLEAN;
    v_active_pass BOOLEAN;

    v_passed INTEGER := 0;
    v_classification pmf_classification;

    v_policy evaluation_policies%ROWTYPE;
    v_evaluation_id BIGINT;
    v_indicators JSONB;
BEGIN
    IF p_cohort_end < p_cohort_start THEN
        RAISE EXCEPTION 'Invalid cohort date range';
    END IF;

    IF p_activity_cutoff < p_cohort_end THEN
        RAISE EXCEPTION 'Activity cutoff must not precede cohort end';
    END IF;

    SELECT *
    INTO v_policy
    FROM evaluation_policies
    WHERE policy_id = p_policy_id
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active evaluation policy not found';
    END IF;

    -- Sean Ellis score and sample size.
    SELECT
        score,
        sample_size
    INTO v_ellis, v_sample
    FROM fn_sean_ellis_score(p_product_id);

    v_ellis := COALESCE(v_ellis, 0);
    v_sample := COALESCE(v_sample, 0);

    -- Overall cohort retention over the selected signup period.
    WITH cohort AS (
        SELECT DISTINCT c.customer_id
        FROM customers c
        JOIN customer_subscriptions s
            ON s.customer_id = c.customer_id
        WHERE s.product_id = p_product_id
          AND c.signup_date BETWEEN p_cohort_start AND p_cohort_end
    ),
    retained AS (
        SELECT DISTINCT u.customer_id
        FROM usage_events u
        JOIN cohort c
            ON c.customer_id = u.customer_id
        WHERE u.product_id = p_product_id
          AND u.event_timestamp::date >= p_activity_cutoff
    )
    SELECT
        ROUND(
            100.0 *
            (SELECT COUNT(*) FROM retained) /
            NULLIF((SELECT COUNT(*) FROM cohort), 0),
            2
        )
    INTO v_retention;

    v_retention := COALESCE(v_retention, 0);

    -- Organic acquisition percentage.
    SELECT organic_percentage
    INTO v_organic
    FROM v_acquisition_metrics
    WHERE product_id = p_product_id;

    v_organic := COALESCE(v_organic, 0);

    -- Verified qualitative evidence.
    SELECT normalized_score
    INTO v_qualitative
    FROM fn_qualitative_score(p_product_id);

    v_qualitative := COALESCE(v_qualitative, 0);

    -- Revenue and active customers.
    SELECT
        monthly_revenue,
        active_customers
    INTO v_revenue, v_active
    FROM v_customer_revenue
    WHERE product_id = p_product_id;

    v_revenue := COALESCE(v_revenue, 0);
    v_active := COALESCE(v_active, 0);

    v_ellis_pass :=
        v_sample >= v_policy.minimum_survey_sample
        AND v_ellis >= v_policy.minimum_ellis_percentage;

    v_retention_pass :=
        v_retention >= v_policy.minimum_retention_percentage;

    v_organic_pass :=
        v_organic >= v_policy.minimum_organic_percentage;

    v_qualitative_pass :=
        v_qualitative >= v_policy.minimum_qualitative_score;

    v_active_pass := v_active > 0;

    v_passed :=
        v_ellis_pass::integer +
        v_retention_pass::integer +
        v_organic_pass::integer +
        v_qualitative_pass::integer +
        v_active_pass::integer;

    IF v_ellis_pass AND v_retention_pass AND v_passed >= 4 THEN
        v_classification := 'strong_pmf_evidence';
    ELSIF v_passed >= 3 THEN
        v_classification := 'emerging_pmf_evidence';
    ELSE
        v_classification := 'pmf_not_validated';
    END IF;

    v_indicators := jsonb_build_object(
        'sean_ellis', v_ellis_pass,
        'retention', v_retention_pass,
        'organic_growth', v_organic_pass,
        'qualitative_evidence', v_qualitative_pass,
        'active_customers', v_active_pass,
        'passed_indicators', v_passed
    );

    INSERT INTO pmf_evaluations (
        product_id,
        policy_id,
        cohort_start,
        cohort_end,
        activity_cutoff,
        ellis_score,
        survey_sample_size,
        retention_rate,
        organic_share,
        qualitative_score,
        monthly_revenue,
        active_customers,
        classification,
        indicators
    )
    VALUES (
        p_product_id,
        p_policy_id,
        p_cohort_start,
        p_cohort_end,
        p_activity_cutoff,
        v_ellis,
        v_sample,
        v_retention,
        v_organic,
        v_qualitative,
        v_revenue,
        v_active,
        v_classification,
        v_indicators
    )
    RETURNING evaluation_id INTO v_evaluation_id;

    RETURN v_evaluation_id;
END;
$$;

-- ------------------------------------------------------------
-- TRANSACTIONAL PMF EVALUATION
-- ------------------------------------------------------------

DO $$
DECLARE
    v_product_id BIGINT;
    v_policy_id BIGINT;
    v_evaluation_id BIGINT;
BEGIN
    SELECT product_id
    INTO v_product_id
    FROM products
    WHERE product_name = 'Market Intelligence Platform';

    SELECT policy_id
    INTO v_policy_id
    FROM evaluation_policies
    WHERE policy_name = 'Standard PMF Evaluation'
      AND active = TRUE;

    v_evaluation_id := fn_evaluate_pmf(
        v_product_id,
        '2026-01-01',
        '2026-03-31',
        '2026-03-01',
        v_policy_id
    );

    RAISE NOTICE 'PMF evaluation created: %', v_evaluation_id;
END;
$$;

-- ------------------------------------------------------------
-- REPORTING QUERIES
-- ------------------------------------------------------------

-- 1. Customer acquisition performance.
SELECT *
FROM v_acquisition_metrics;

-- 2. Sean Ellis survey performance.
SELECT
    p.product_name,
    s.score,
    s.sample_size,
    s.very_disappointed
FROM products p
CROSS JOIN LATERAL fn_sean_ellis_score(p.product_id) s;

-- 3. Monthly cohort retention.
SELECT *
FROM v_cohort_retention
ORDER BY cohort_month, month_number;

-- 4. Customer revenue and active customer reporting.
SELECT *
FROM v_customer_revenue;

-- 5. Qualitative signal distribution.
SELECT
    signal_type,
    COUNT(*) AS signal_count,
    ROUND(AVG(strength), 2) AS average_strength,
    COUNT(*) FILTER (WHERE verified) AS verified_count
FROM qualitative_signals
GROUP BY signal_type
ORDER BY signal_count DESC;

-- 6. PMF evaluation history.
SELECT
    p.product_name,
    e.evaluation_date,
    e.ellis_score,
    e.survey_sample_size,
    e.retention_rate,
    e.organic_share,
    e.qualitative_score,
    e.classification,
    e.indicators
FROM pmf_evaluations e
JOIN products p
    ON p.product_id = e.product_id
ORDER BY e.evaluation_date DESC;

-- 7. Latest evaluation per product.
SELECT DISTINCT ON (product_id)
    product_id,
    evaluation_date,
    classification,
    indicators
FROM pmf_evaluations
ORDER BY product_id, evaluation_date DESC, evaluation_id DESC;

-- 8. Identify customers without recent usage.
SELECT
    c.external_customer_id,
    MAX(u.event_timestamp) AS last_usage,
    c.is_active
FROM customers c
LEFT JOIN usage_events u
    ON u.customer_id = c.customer_id
GROUP BY c.customer_id, c.external_customer_id, c.is_active
HAVING MAX(u.event_timestamp) IS NULL
    OR MAX(u.event_timestamp) < NOW() - INTERVAL '30 days';

-- 9. Compare organic and paid acquisition.
SELECT
    acquisition_source,
    COUNT(*) AS customers,
    ROUND(
        AVG(s.monthly_revenue),
        2
    ) AS average_monthly_revenue
FROM customers c
JOIN customer_subscriptions s
    ON s.customer_id = c.customer_id
WHERE s.is_current = TRUE
GROUP BY acquisition_source
ORDER BY customers DESC;

-- 10. Review survey sample adequacy.
SELECT
    product_id,
    COUNT(*) AS survey_responses,
    COUNT(*) FILTER (
        WHERE answer = 'very_disappointed'
    ) AS very_disappointed_count,
    COUNT(*) < 40 AS sample_below_standard
FROM sean_ellis_surveys
GROUP BY product_id;

COMMIT;

-- ============================================================
-- END OF PRODUCT-MARKET FIT DATABASE
-- ============================================================
