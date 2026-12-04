BEGIN;

CREATE SCHEMA IF NOT EXISTS pricing;

SET search_path TO pricing, public;

CREATE TYPE pricing_strategy AS ENUM (
    'cost_plus',
    'value_based',
    'competitive',
    'freemium',
    'subscription',
    'usage_based'
);

CREATE TYPE billing_period AS ENUM (
    'monthly',
    'annual'
);

CREATE TYPE approval_status AS ENUM (
    'draft',
    'pending',
    'approved',
    'rejected',
    'withdrawn'
);

CREATE TYPE customer_status AS ENUM (
    'trial',
    'active',
    'suspended',
    'cancelled'
);

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sku VARCHAR(40) NOT NULL UNIQUE,
    product_name VARCHAR(150) NOT NULL,
    currency CHAR(3) NOT NULL DEFAULT 'INR',
    unit_cost NUMERIC(14,2) NOT NULL CHECK (unit_cost >= 0),
    perceived_value NUMERIC(14,2) NOT NULL CHECK (perceived_value >= 0),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (currency ~ '^[A-Z]{3}$')
);

CREATE TABLE competitor_prices (
    competitor_price_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    competitor_name VARCHAR(150) NOT NULL,
    observed_price NUMERIC(14,2) NOT NULL CHECK (observed_price > 0),
    observed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    source_reference TEXT,
    UNIQUE (product_id, competitor_name, observed_at)
);

CREATE TABLE pricing_plans (
    plan_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    plan_name VARCHAR(100) NOT NULL,
    strategy pricing_strategy NOT NULL,
    billing billing_period,
    base_price NUMERIC(14,2) NOT NULL CHECK (base_price >= 0),
    unit_rate NUMERIC(14,6) NOT NULL DEFAULT 0 CHECK (unit_rate >= 0),
    included_units BIGINT NOT NULL DEFAULT 0 CHECK (included_units >= 0),
    minimum_charge NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (minimum_charge >= 0),
    free_usage_limit BIGINT NOT NULL DEFAULT 0 CHECK (free_usage_limit >= 0),
    premium_usage_limit BIGINT NOT NULL DEFAULT 0 CHECK (premium_usage_limit >= 0),
    annual_discount_percent NUMERIC(5,2) NOT NULL DEFAULT 0
        CHECK (annual_discount_percent >= 0 AND annual_discount_percent < 100),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    valid_until TIMESTAMPTZ,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    CHECK (valid_until IS NULL OR valid_until > valid_from),
    CHECK (
        strategy <> 'freemium'
        OR premium_usage_limit > free_usage_limit
    ),
    CHECK (
        strategy <> 'subscription'
        OR billing IS NOT NULL
    ),
    UNIQUE (product_id, plan_name, valid_from)
);

CREATE TABLE pricing_calculations (
    calculation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    strategy pricing_strategy NOT NULL,
    calculated_price NUMERIC(14,2) NOT NULL CHECK (calculated_price >= 0),
    unit_cost NUMERIC(14,2) NOT NULL CHECK (unit_cost >= 0),
    reference_value NUMERIC(14,2),
    markup_percent NUMERIC(8,2),
    capture_percent NUMERIC(8,2),
    competitor_median NUMERIC(14,2),
    adjustment_percent NUMERIC(8,2),
    calculation_inputs JSONB NOT NULL DEFAULT '{}'::jsonb,
    calculated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (jsonb_typeof(calculation_inputs) = 'object'),
    CHECK (capture_percent IS NULL OR capture_percent BETWEEN 0 AND 100)
);

CREATE TABLE users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email VARCHAR(255) NOT NULL UNIQUE,
    full_name VARCHAR(150) NOT NULL,
    department VARCHAR(80) NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE pricing_approvals (
    approval_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calculation_id BIGINT NOT NULL
        REFERENCES pricing_calculations(calculation_id),
    reviewer_id BIGINT NOT NULL REFERENCES users(user_id),
    status approval_status NOT NULL DEFAULT 'pending',
    independent_reviewer BOOLEAN NOT NULL DEFAULT FALSE,
    comments TEXT,
    decided_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (calculation_id, reviewer_id),
    CHECK (
        (status = 'approved' AND decided_at IS NOT NULL)
        OR status <> 'approved'
    )
);

CREATE TABLE approval_policies (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT REFERENCES products(product_id),
    strategy pricing_strategy,
    minimum_approvals INTEGER NOT NULL DEFAULT 1 CHECK (minimum_approvals >= 1),
    minimum_margin_percent NUMERIC(8,2) NOT NULL DEFAULT 0
        CHECK (minimum_margin_percent BETWEEN 0 AND 100),
    maximum_value_capture_percent NUMERIC(8,2) NOT NULL DEFAULT 100
        CHECK (maximum_value_capture_percent BETWEEN 0 AND 100),
    require_independent_approval BOOLEAN NOT NULL DEFAULT FALSE,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE customers (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) UNIQUE,
    status customer_status NOT NULL DEFAULT 'trial',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customers(customer_id),
    plan_id BIGINT NOT NULL REFERENCES pricing_plans(plan_id),
    billing billing_period NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE,
    agreed_price NUMERIC(14,2) NOT NULL CHECK (agreed_price >= 0),
    auto_renew BOOLEAN NOT NULL DEFAULT TRUE,
    CHECK (end_date IS NULL OR end_date >= start_date)
);

CREATE TABLE usage_records (
    usage_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscription_id BIGINT NOT NULL REFERENCES subscriptions(subscription_id),
    usage_period DATE NOT NULL,
    units BIGINT NOT NULL CHECK (units >= 0),
    UNIQUE (subscription_id, usage_period)
);

CREATE TABLE invoices (
    invoice_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscription_id BIGINT NOT NULL REFERENCES subscriptions(subscription_id),
    billing_period_start DATE NOT NULL,
    billing_period_end DATE NOT NULL,
    base_amount NUMERIC(14,2) NOT NULL CHECK (base_amount >= 0),
    usage_amount NUMERIC(14,2) NOT NULL CHECK (usage_amount >= 0),
    total_amount NUMERIC(14,2) GENERATED ALWAYS AS
        (base_amount + usage_amount) STORED,
    issued_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (subscription_id, billing_period_start),
    CHECK (billing_period_end >= billing_period_start)
);

CREATE TABLE pricing_experiments (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    experiment_name VARCHAR(150) NOT NULL,
    control_price NUMERIC(14,2) NOT NULL CHECK (control_price >= 0),
    test_price NUMERIC(14,2) NOT NULL CHECK (test_price >= 0),
    control_customers INTEGER NOT NULL DEFAULT 0 CHECK (control_customers >= 0),
    test_customers INTEGER NOT NULL DEFAULT 0 CHECK (test_customers >= 0),
    control_conversions INTEGER NOT NULL DEFAULT 0 CHECK (control_conversions >= 0),
    test_conversions INTEGER NOT NULL DEFAULT 0 CHECK (test_conversions >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (control_conversions <= control_customers),
    CHECK (test_conversions <= test_customers)
);

CREATE INDEX idx_competitor_product_observed
    ON competitor_prices(product_id, observed_at DESC);

CREATE INDEX idx_calculations_product_date
    ON pricing_calculations(product_id, calculated_at DESC);

CREATE INDEX idx_approvals_pending
    ON pricing_approvals(calculation_id)
    WHERE status = 'pending';

CREATE INDEX idx_plans_active
    ON pricing_plans(product_id, strategy)
    WHERE active = TRUE;

CREATE INDEX idx_subscriptions_customer
    ON subscriptions(customer_id, start_date DESC);

CREATE INDEX idx_usage_period
    ON usage_records(usage_period, subscription_id);

CREATE INDEX idx_experiments_product
    ON pricing_experiments(product_id, created_at DESC);

-- Prevent accidental modification of historical calculation inputs.
CREATE FUNCTION prevent_calculation_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION
        'Pricing calculations are immutable; create a new calculation';
END;
$$;

CREATE TRIGGER trg_immutable_calculation
BEFORE UPDATE OR DELETE ON pricing_calculations
FOR EACH ROW
EXECUTE FUNCTION prevent_calculation_modification();

-- Validate that approval decisions have a valid reviewer.
CREATE FUNCTION validate_pricing_approval()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    reviewer_active BOOLEAN;
BEGIN
    SELECT active
    INTO reviewer_active
    FROM users
    WHERE user_id = NEW.reviewer_id;

    IF reviewer_active IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Reviewer is inactive or does not exist';
    END IF;

    IF NEW.status = 'approved' AND NEW.decided_at IS NULL THEN
        NEW.decided_at := CURRENT_TIMESTAMP;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_pricing_approval
BEFORE INSERT OR UPDATE ON pricing_approvals
FOR EACH ROW
EXECUTE FUNCTION validate_pricing_approval();

-- Calculate a strategy-specific price from validated product data.
CREATE FUNCTION calculate_price(
    p_product_id BIGINT,
    p_strategy pricing_strategy,
    p_parameter NUMERIC DEFAULT 0,
    p_secondary NUMERIC DEFAULT 0
)
RETURNS NUMERIC(14,2)
LANGUAGE plpgsql
AS $$
DECLARE
    v_cost NUMERIC(14,2);
    v_value NUMERIC(14,2);
    v_price NUMERIC(14,2);
    v_median NUMERIC(14,2);
BEGIN
    SELECT unit_cost, perceived_value
    INTO v_cost, v_value
    FROM products
    WHERE product_id = p_product_id
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active product not found';
    END IF;

    IF p_parameter < 0 OR p_secondary < 0 THEN
        RAISE EXCEPTION 'Pricing parameters cannot be negative';
    END IF;

    CASE p_strategy
        WHEN 'cost_plus' THEN
            v_price := v_cost * (1 + p_parameter / 100);

        WHEN 'value_based' THEN
            IF p_parameter > 100 THEN
                RAISE EXCEPTION 'Value capture cannot exceed 100 percent';
            END IF;

            v_price := v_value * p_parameter / 100;

        WHEN 'competitive' THEN
            IF p_parameter > 100 THEN
                RAISE EXCEPTION 'Competitive adjustment exceeds limit';
            END IF;

            SELECT percentile_cont(0.5)
                WITHIN GROUP (ORDER BY observed_price)
            INTO v_median
            FROM competitor_prices
            WHERE product_id = p_product_id;

            IF v_median IS NULL THEN
                RAISE EXCEPTION 'No competitor prices available';
            END IF;

            v_price := v_median * (1 + p_parameter / 100);

        WHEN 'freemium' THEN
            v_price := p_parameter;

        WHEN 'subscription' THEN
            v_price := p_parameter;

        WHEN 'usage_based' THEN
            v_price := GREATEST(
                p_parameter * p_secondary,
                0
            );
    END CASE;

    IF v_price < 0 THEN
        RAISE EXCEPTION 'Calculated price cannot be negative';
    END IF;

    RETURN ROUND(v_price, 2);
END;
$$;

-- Calculate approval and policy eligibility independently of pricing.
CREATE FUNCTION evaluate_pricing_eligibility(
    p_calculation_id BIGINT
)
RETURNS TABLE (
    calculation_id BIGINT,
    eligible BOOLEAN,
    eligible_approvals BIGINT,
    required_approvals INTEGER,
    violations TEXT[]
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_calculation pricing_calculations%ROWTYPE;
    v_policy approval_policies%ROWTYPE;
    v_count BIGINT;
    v_independent BOOLEAN;
    v_violations TEXT[] := ARRAY[]::TEXT[];
    v_margin NUMERIC;
BEGIN
    SELECT *
    INTO v_calculation
    FROM pricing_calculations
    WHERE pricing_calculations.calculation_id =
          p_calculation_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pricing calculation not found';
    END IF;

    SELECT *
    INTO v_policy
    FROM approval_policies
    WHERE active = TRUE
      AND (product_id IS NULL OR product_id = v_calculation.product_id)
      AND (strategy IS NULL OR strategy = v_calculation.strategy)
    ORDER BY
        (product_id IS NOT NULL)::INTEGER DESC,
        (strategy IS NOT NULL)::INTEGER DESC,
        created_at DESC
    LIMIT 1;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No active approval policy found';
    END IF;

    SELECT
        COUNT(DISTINCT reviewer_id),
        COALESCE(BOOL_OR(independent_reviewer), FALSE)
    INTO v_count, v_independent
    FROM pricing_approvals
    WHERE pricing_approvals.calculation_id = p_calculation_id
      AND status = 'approved'
      AND EXISTS (
          SELECT 1
          FROM users u
          WHERE u.user_id = pricing_approvals.reviewer_id
            AND u.active = TRUE
      );

    IF v_count < v_policy.minimum_approvals THEN
        v_violations := array_append(
            v_violations,
            'Insufficient eligible approvals'
        );
    END IF;

    IF v_policy.require_independent_approval
       AND NOT v_independent THEN
        v_violations := array_append(
            v_violations,
            'Independent approval required'
        );
    END IF;

    IF v_calculation.strategy = 'cost_plus' THEN
        IF v_calculation.calculated_price > 0 THEN
            v_margin :=
                (v_calculation.calculated_price - v_calculation.unit_cost)
                / v_calculation.calculated_price * 100;
        ELSE
            v_margin := 0;
        END IF;

        IF v_margin < v_policy.minimum_margin_percent THEN
            v_violations := array_append(
                v_violations,
                'Minimum gross margin not satisfied'
            );
        END IF;
    END IF;

    IF v_calculation.strategy = 'value_based'
       AND COALESCE(v_calculation.capture_percent, 0)
           > v_policy.maximum_value_capture_percent THEN
        v_violations := array_append(
            v_violations,
            'Value capture exceeds policy'
        );
    END IF;

    RETURN QUERY SELECT
        p_calculation_id,
        cardinality(v_violations) = 0,
        v_count,
        v_policy.minimum_approvals,
        v_violations;
END;
$$;

-- Create a price calculation and its audit record atomically.
CREATE PROCEDURE record_pricing_calculation(
    p_product_id BIGINT,
    p_strategy pricing_strategy,
    p_parameter NUMERIC,
    p_secondary NUMERIC DEFAULT 0
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_price NUMERIC(14,2);
    v_cost NUMERIC(14,2);
BEGIN
    SELECT unit_cost
    INTO v_cost
    FROM products
    WHERE product_id = p_product_id
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product unavailable';
    END IF;

    v_price := calculate_price(
        p_product_id,
        p_strategy,
        p_parameter,
        p_secondary
    );

    INSERT INTO pricing_calculations (
        product_id,
        strategy,
        calculated_price,
        unit_cost,
        reference_value,
        markup_percent,
        capture_percent,
        competitor_median,
        adjustment_percent,
        calculation_inputs
    )
    VALUES (
        p_product_id,
        p_strategy,
        v_price,
        v_cost,
        CASE WHEN p_strategy = 'value_based'
             THEN (SELECT perceived_value FROM products
                   WHERE product_id = p_product_id)
             ELSE NULL END,
        CASE WHEN p_strategy = 'cost_plus' THEN p_parameter END,
        CASE WHEN p_strategy = 'value_based' THEN p_parameter END,
        CASE WHEN p_strategy = 'competitive'
             THEN (SELECT percentile_cont(0.5)
                   WITHIN GROUP (ORDER BY observed_price)
                   FROM competitor_prices
                   WHERE product_id = p_product_id)
             ELSE NULL END,
        CASE WHEN p_strategy = 'competitive' THEN p_parameter END,
        jsonb_build_object(
            'parameter', p_parameter,
            'secondary_parameter', p_secondary
        )
    );
END;
$$;

-- Seed products and market observations.
INSERT INTO products (
    sku, product_name, currency, unit_cost, perceived_value
)
VALUES
    ('SAAS-001', 'Business Intelligence Platform', 'INR', 450, 5000),
    ('API-002', 'Data Processing API', 'INR', 100, 3000),
    ('SEC-003', 'Enterprise Security Platform', 'INR', 1500, 12000);

INSERT INTO competitor_prices (
    product_id, competitor_name, observed_price
)
SELECT p.product_id, v.competitor_name, v.price
FROM products p
CROSS JOIN (
    VALUES
        ('Competitor A', 999::NUMERIC),
        ('Competitor B', 1299::NUMERIC),
        ('Competitor C', 1499::NUMERIC),
        ('Competitor D', 1799::NUMERIC)
) AS v(competitor_name, price)
WHERE p.sku = 'SAAS-001';

INSERT INTO users (email, full_name, department)
VALUES
    ('finance@example.com', 'Finance Reviewer', 'Finance'),
    ('product@example.com', 'Product Reviewer', 'Product'),
    ('director@example.com', 'Pricing Director', 'Management');

INSERT INTO approval_policies (
    product_id,
    strategy,
    minimum_approvals,
    minimum_margin_percent,
    maximum_value_capture_percent,
    require_independent_approval
)
SELECT
    p.product_id,
    NULL,
    2,
    10,
    50,
    TRUE
FROM products p
WHERE p.sku = 'SAAS-001';

INSERT INTO approval_policies (
    product_id,
    strategy,
    minimum_approvals,
    minimum_margin_percent,
    maximum_value_capture_percent,
    require_independent_approval
)
VALUES (
    NULL,
    NULL,
    1,
    5,
    60,
    FALSE
);

-- Generate six independent strategy calculations.
CALL record_pricing_calculation(1, 'cost_plus', 50, 0);
CALL record_pricing_calculation(1, 'value_based', 25, 0);
CALL record_pricing_calculation(1, 'competitive', -5, 0);
CALL record_pricing_calculation(1, 'freemium', 999, 0);
CALL record_pricing_calculation(1, 'subscription', 1200, 0);
CALL record_pricing_calculation(1, 'usage_based', 0.8, 2000);

-- Create a second value-based calculation that exceeds a restrictive policy.
INSERT INTO pricing_calculations (
    product_id,
    strategy,
    calculated_price,
    unit_cost,
    reference_value,
    capture_percent
)
VALUES (1, 'value_based', 3000, 450, 5000, 60);

-- Review decisions for the first calculation.
INSERT INTO pricing_approvals (
    calculation_id,
    reviewer_id,
    status,
    independent_reviewer,
    comments
)
VALUES
    (1, 1, 'approved', TRUE, 'Cost and margin verified'),
    (1, 2, 'approved', FALSE, 'Product positioning accepted');

-- One approval only: intentionally insufficient.
INSERT INTO pricing_approvals (
    calculation_id,
    reviewer_id,
    status,
    independent_reviewer,
    comments
)
VALUES
    (2, 1, 'approved', TRUE, 'Value assessment reviewed');

-- A rejected proposal does not count as an approval.
INSERT INTO pricing_approvals (
    calculation_id,
    reviewer_id,
    status,
    comments
)
VALUES
    (3, 3, 'rejected', 'Competitive positioning rejected');

-- Subscription and usage examples.
INSERT INTO pricing_plans (
    product_id,
    plan_name,
    strategy,
    billing,
    base_price,
    unit_rate,
    included_units,
    minimum_charge
)
VALUES
    (1, 'Business Monthly', 'subscription', 'monthly', 1200, 0, 0, 0),
    (1, 'Business Annual', 'subscription', 'annual', 12240, 0, 0, 0),
    (1, 'API Consumption', 'usage_based', NULL, 0, 0.80, 500, 100),
    (1, 'Free Tier', 'freemium', NULL, 0, 0, 0, 0);

INSERT INTO customers (customer_name, email, status)
VALUES
    ('Acme Corporation', 'billing@acme.example', 'active'),
    ('Northstar Analytics', 'accounts@northstar.example', 'trial');

INSERT INTO subscriptions (
    customer_id,
    plan_id,
    billing,
    start_date,
    agreed_price
)
VALUES
    (1, 2, 'annual', CURRENT_DATE, 12240),
    (2, 1, 'monthly', CURRENT_DATE, 1200);

INSERT INTO usage_records (
    subscription_id,
    usage_period,
    units
)
VALUES
    (1, CURRENT_DATE, 2500),
    (2, CURRENT_DATE, 100);

-- Pricing experiment with conversion data.
INSERT INTO pricing_experiments (
    product_id,
    experiment_name,
    control_price,
    test_price,
    control_customers,
    test_customers,
    control_conversions,
    test_conversions
)
VALUES (
    1,
    'Annual price experiment',
    1200,
    1100,
    1000,
    1000,
    100,
    130
);

-- Report current pricing calculations.
CREATE VIEW pricing_calculation_report AS
SELECT
    c.calculation_id,
    p.sku,
    p.product_name,
    c.strategy,
    c.calculated_price,
    p.currency,
    c.calculated_at,
    COUNT(a.approval_id) FILTER (
        WHERE a.status = 'approved'
    ) AS approval_count,
    COUNT(a.approval_id) FILTER (
        WHERE a.status = 'pending'
    ) AS pending_count,
    COUNT(a.approval_id) FILTER (
        WHERE a.status = 'rejected'
    ) AS rejection_count
FROM pricing_calculations c
JOIN products p ON p.product_id = c.product_id
LEFT JOIN pricing_approvals a
    ON a.calculation_id = c.calculation_id
GROUP BY
    c.calculation_id,
    p.sku,
    p.product_name,
    c.strategy,
    c.calculated_price,
    p.currency,
    c.calculated_at;

-- Retrieve all strategy calculations.
SELECT * FROM pricing_calculation_report
ORDER BY calculation_id;

-- Evaluate approval and pricing eligibility.
SELECT *
FROM evaluate_pricing_eligibility(1);

SELECT *
FROM evaluate_pricing_eligibility(2);

SELECT *
FROM evaluate_pricing_eligibility(7);

-- Aggregate market competitor information.
SELECT
    p.sku,
    COUNT(cp.competitor_price_id) AS competitor_count,
    MIN(cp.observed_price) AS minimum_price,
    percentile_cont(0.5)
        WITHIN GROUP (ORDER BY cp.observed_price) AS median_price,
    MAX(cp.observed_price) AS maximum_price,
    AVG(cp.observed_price) AS average_price
FROM products p
LEFT JOIN competitor_prices cp
    ON cp.product_id = p.product_id
GROUP BY p.sku;

-- Calculate subscription revenue and usage charges.
SELECT
    s.subscription_id,
    c.customer_name,
    pl.plan_name,
    s.agreed_price,
    COALESCE(u.units, 0) AS consumed_units,
    GREATEST(
        COALESCE(u.units, 0) - pl.included_units,
        0
    ) * pl.unit_rate AS variable_usage_charge,
    GREATEST(
        COALESCE(u.units, 0) - pl.included_units,
        0
    ) * pl.unit_rate + s.agreed_price AS estimated_total
FROM subscriptions s
JOIN customers c ON c.customer_id = s.customer_id
JOIN pricing_plans pl ON pl.plan_id = s.plan_id
LEFT JOIN usage_records u
    ON u.subscription_id = s.subscription_id
   AND u.usage_period = CURRENT_DATE;

-- Calculate contribution margin and break-even customers.
WITH assumptions AS (
    SELECT
        1200::NUMERIC AS selling_price,
        350::NUMERIC AS variable_cost,
        250000::NUMERIC AS fixed_cost
),
contribution AS (
    SELECT
        *,
        selling_price - variable_cost AS unit_contribution
    FROM assumptions
)
SELECT
    selling_price,
    variable_cost,
    fixed_cost,
    unit_contribution,
    CASE
        WHEN unit_contribution > 0
        THEN CEIL(fixed_cost / unit_contribution)
        ELSE NULL
    END AS break_even_customers
FROM contribution;

-- Compare control and test conversion rates.
SELECT
    experiment_name,
    control_price,
    test_price,
    control_conversions,
    test_conversions,
    ROUND(
        100.0 * control_conversions /
        NULLIF(control_customers, 0), 2
    ) AS control_conversion_percent,
    ROUND(
        100.0 * test_conversions /
        NULLIF(test_customers, 0), 2
    ) AS test_conversion_percent
FROM pricing_experiments;

-- Process a usage invoice within a transaction.
DO $$
DECLARE
    v_subscription BIGINT := 1;
    v_plan pricing_plans%ROWTYPE;
    v_usage BIGINT;
    v_base NUMERIC(14,2);
    v_usage_charge NUMERIC(14,2);
BEGIN
    SELECT pl.*
    INTO v_plan
    FROM subscriptions s
    JOIN pricing_plans pl ON pl.plan_id = s.plan_id
    WHERE s.subscription_id = v_subscription
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Subscription not found';
    END IF;

    SELECT COALESCE(units, 0)
    INTO v_usage
    FROM usage_records
    WHERE subscription_id = v_subscription
      AND usage_period = CURRENT_DATE;

    v_usage := COALESCE(v_usage, 0);

    v_base := v_plan.base_price;

    v_usage_charge := GREATEST(
        (v_usage - v_plan.included_units)::NUMERIC,
        0
    ) * v_plan.unit_rate;

    v_usage_charge := GREATEST(
        v_usage_charge,
        v_plan.minimum_charge
    );

    INSERT INTO invoices (
        subscription_id,
        billing_period_start,
        billing_period_end,
        base_amount,
        usage_amount
    )
    VALUES (
        v_subscription,
        CURRENT_DATE,
        CURRENT_DATE,
        v_base,
        v_usage_charge
    )
    ON CONFLICT (subscription_id, billing_period_start)
    DO NOTHING;

    RAISE NOTICE 'Invoice processing completed for subscription %',
        v_subscription;
END;
$$;

-- Retrieve invoice records.
SELECT
    i.invoice_id,
    c.customer_name,
    i.billing_period_start,
    i.base_amount,
    i.usage_amount,
    i.total_amount
FROM invoices i
JOIN subscriptions s ON s.subscription_id = i.subscription_id
JOIN customers c ON c.customer_id = s.customer_id
ORDER BY i.issued_at DESC;

-- Validate pricing plans and identify inactive or expired plans.
SELECT
    plan_id,
    plan_name,
    strategy,
    base_price,
    active,
    valid_until,
    CASE
        WHEN NOT active THEN 'Inactive'
        WHEN valid_until IS NOT NULL
             AND valid_until <= CURRENT_TIMESTAMP THEN 'Expired'
        ELSE 'Available'
    END AS plan_state
FROM pricing_plans;

COMMIT;
