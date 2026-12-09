
-- ============================================================
-- PRODUCT SCALING MANAGEMENT PLATFORM
-- PostgreSQL 15+
--
-- Models:
-- Products, services, teams, regions, deployments, traffic,
-- scaling decisions, costs, reliability, SLOs and governance.
--
-- Execute using a PostgreSQL account authorized to create
-- schemas, tables, functions, triggers and indexes.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS product_scaling;

SET search_path TO product_scaling, public;

-- ------------------------------------------------------------
-- 1. DOMAIN TYPES
-- ------------------------------------------------------------

CREATE TYPE region_status AS ENUM (
    'active',
    'degraded',
    'offline'
);

CREATE TYPE deployment_status AS ENUM (
    'planned',
    'deployed',
    'failed',
    'rolled_back'
);

CREATE TYPE scaling_action AS ENUM (
    'scale_out',
    'scale_in',
    'maintain',
    'saturated'
);

CREATE TYPE incident_severity AS ENUM (
    'low',
    'medium',
    'high',
    'critical'
);

-- ------------------------------------------------------------
-- 2. PRODUCT AND ORGANIZATIONAL STRUCTURE
-- ------------------------------------------------------------

CREATE TABLE teams (
    team_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    team_name VARCHAR(120) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (length(trim(team_name)) > 0)
);

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_code VARCHAR(40) NOT NULL UNIQUE,
    product_name VARCHAR(200) NOT NULL,
    monthly_budget NUMERIC(14,2) NOT NULL,
    current_spend NUMERIC(14,2) NOT NULL DEFAULT 0,
    lifecycle_status VARCHAR(20) NOT NULL DEFAULT 'active',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT product_budget_positive
        CHECK (monthly_budget > 0),

    CONSTRAINT product_spend_nonnegative
        CHECK (current_spend >= 0),

    CONSTRAINT product_status_valid
        CHECK (lifecycle_status IN (
            'active', 'maintenance', 'retired'
        ))
);

CREATE TABLE responsibilities (
    responsibility_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    responsibility_code VARCHAR(40) NOT NULL UNIQUE,
    responsibility_name VARCHAR(120) NOT NULL
);

CREATE TABLE team_assignments (
    assignment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    responsibility_id BIGINT NOT NULL
        REFERENCES responsibilities(responsibility_id),
    team_id BIGINT NOT NULL REFERENCES teams(team_id),
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE(product_id, responsibility_id)
);

-- ------------------------------------------------------------
-- 3. REGIONAL INFRASTRUCTURE AND LOCALIZATION
-- ------------------------------------------------------------

CREATE TABLE regions (
    region_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_code VARCHAR(30) NOT NULL UNIQUE,
    country_name VARCHAR(100) NOT NULL,
    language_code VARCHAR(15) NOT NULL,
    currency_code CHAR(3) NOT NULL,
    timezone_name VARCHAR(80) NOT NULL,
    status region_status NOT NULL DEFAULT 'active',
    data_residency_required BOOLEAN NOT NULL DEFAULT FALSE,

    CHECK (currency_code ~ '^[A-Z]{3}$')
);

CREATE TABLE product_regions (
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    regional_monthly_budget NUMERIC(14,2),
    activated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY(product_id, region_id),

    CHECK (
        regional_monthly_budget IS NULL OR
        regional_monthly_budget > 0
    )
);

-- ------------------------------------------------------------
-- 4. SERVICE AND INFRASTRUCTURE DEFINITIONS
-- ------------------------------------------------------------

CREATE TABLE services (
    service_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    service_name VARCHAR(100) NOT NULL,
    minimum_replicas INTEGER NOT NULL,
    current_replicas INTEGER NOT NULL,
    maximum_replicas INTEGER NOT NULL,
    capacity_per_replica NUMERIC(14,2) NOT NULL,
    target_utilization NUMERIC(5,2) NOT NULL DEFAULT 70,
    critical_service BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE(product_id, service_name),

    CHECK (minimum_replicas >= 1),
    CHECK (minimum_replicas <= current_replicas),
    CHECK (current_replicas <= maximum_replicas),
    CHECK (maximum_replicas >= 1),
    CHECK (capacity_per_replica > 0),
    CHECK (
        target_utilization > 0 AND
        target_utilization <= 100
    )
);

CREATE INDEX idx_services_product
    ON services(product_id);

-- ------------------------------------------------------------
-- 5. DEMAND OBSERVATIONS
-- ------------------------------------------------------------

CREATE TABLE demand_observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    service_id BIGINT NOT NULL REFERENCES services(service_id),
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    observed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    requests_per_second NUMERIC(14,2) NOT NULL,
    cpu_utilization NUMERIC(5,2),
    memory_utilization NUMERIC(5,2),

    CHECK (requests_per_second >= 0),
    CHECK (
        cpu_utilization IS NULL OR
        cpu_utilization BETWEEN 0 AND 100
    ),
    CHECK (
        memory_utilization IS NULL OR
        memory_utilization BETWEEN 0 AND 100
    )
);

CREATE INDEX idx_demand_service_time
    ON demand_observations(service_id, observed_at DESC);

CREATE INDEX idx_demand_region_time
    ON demand_observations(region_id, observed_at DESC);

-- ------------------------------------------------------------
-- 6. SCALING DECISIONS
-- ------------------------------------------------------------

CREATE TABLE scaling_decisions (
    decision_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    service_id BIGINT NOT NULL REFERENCES services(service_id),
    observation_id BIGINT REFERENCES demand_observations(observation_id),
    action scaling_action NOT NULL,
    previous_replicas INTEGER NOT NULL,
    desired_replicas INTEGER NOT NULL,
    forecast_requests NUMERIC(14,2) NOT NULL,
    calculated_capacity NUMERIC(14,2) NOT NULL,
    utilization NUMERIC(8,2) NOT NULL,
    decision_reason TEXT NOT NULL,
    decided_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CHECK (previous_replicas >= 1),
    CHECK (desired_replicas >= 1),
    CHECK (forecast_requests >= 0),
    CHECK (calculated_capacity > 0),
    CHECK (utilization >= 0)
);

CREATE INDEX idx_scaling_decisions_service_time
    ON scaling_decisions(service_id, decided_at DESC);

-- ------------------------------------------------------------
-- 7. DEPLOYMENTS AND RELEASE MANAGEMENT
-- ------------------------------------------------------------

CREATE TABLE deployments (
    deployment_id UUID PRIMARY KEY,
    service_id BIGINT NOT NULL REFERENCES services(service_id),
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    version VARCHAR(80) NOT NULL,
    status deployment_status NOT NULL DEFAULT 'planned',
    health_check_passed BOOLEAN,
    rollback_reason TEXT,
    deployed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,

    CHECK (length(trim(version)) > 0),

    CHECK (
        status <> 'deployed' OR health_check_passed IS TRUE
    ),

    CHECK (
        status <> 'rolled_back' OR
        rollback_reason IS NOT NULL
    )
);

CREATE INDEX idx_deployments_service_time
    ON deployments(service_id, deployed_at DESC);

-- ------------------------------------------------------------
-- 8. RELIABILITY AND SLO GOVERNANCE
-- ------------------------------------------------------------

CREATE TABLE slo_policies (
    slo_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    service_id BIGINT REFERENCES services(service_id),
    availability_target NUMERIC(6,3) NOT NULL,
    latency_p95_target_ms NUMERIC(12,2) NOT NULL,
    monthly_error_budget NUMERIC(8,6) NOT NULL,
    effective_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,

    CHECK (
        availability_target > 0 AND
        availability_target <= 100
    ),
    CHECK (latency_p95_target_ms > 0),
    CHECK (
        monthly_error_budget >= 0 AND
        monthly_error_budget < 1
    )
);

CREATE TABLE reliability_observations (
    reliability_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    service_id BIGINT NOT NULL REFERENCES services(service_id),
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    measured_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    total_requests BIGINT NOT NULL,
    failed_requests BIGINT NOT NULL,
    p95_latency_ms NUMERIC(12,2) NOT NULL,

    CHECK (total_requests >= 0),
    CHECK (failed_requests >= 0),
    CHECK (failed_requests <= total_requests),
    CHECK (p95_latency_ms >= 0)
);

CREATE INDEX idx_reliability_service_time
    ON reliability_observations(service_id, measured_at DESC);

-- ------------------------------------------------------------
-- 9. OPERATIONAL INCIDENTS
-- ------------------------------------------------------------

CREATE TABLE incidents (
    incident_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    service_id BIGINT REFERENCES services(service_id),
    region_id BIGINT REFERENCES regions(region_id),
    severity incident_severity NOT NULL,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    detected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at TIMESTAMPTZ,
    assigned_team_id BIGINT REFERENCES teams(team_id),

    CHECK (length(trim(title)) > 0),
    CHECK (
        resolved_at IS NULL OR
        resolved_at >= detected_at
    )
);

CREATE INDEX idx_incidents_open
    ON incidents(product_id, detected_at DESC)
    WHERE resolved_at IS NULL;

-- ------------------------------------------------------------
-- 10. INFRASTRUCTURE COST TRACKING
-- ------------------------------------------------------------

CREATE TABLE infrastructure_costs (
    cost_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    service_id BIGINT REFERENCES services(service_id),
    region_id BIGINT REFERENCES regions(region_id),
    billing_period DATE NOT NULL,
    cost_category VARCHAR(60) NOT NULL,
    amount NUMERIC(14,2) NOT NULL,
    currency_code CHAR(3) NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CHECK (amount >= 0),
    CHECK (currency_code ~ '^[A-Z]{3}$')
);

CREATE INDEX idx_cost_product_period
    ON infrastructure_costs(product_id, billing_period);

-- ------------------------------------------------------------
-- 11. AUTOMATIC SERVICE VALIDATION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_service_replicas()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.current_replicas < NEW.minimum_replicas
       OR NEW.current_replicas > NEW.maximum_replicas THEN
        RAISE EXCEPTION
            'Replica count % outside permitted range [% - %]',
            NEW.current_replicas,
            NEW.minimum_replicas,
            NEW.maximum_replicas;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_service_replicas
BEFORE INSERT OR UPDATE OF
    current_replicas,
    minimum_replicas,
    maximum_replicas
ON services
FOR EACH ROW
EXECUTE FUNCTION validate_service_replicas();

-- ------------------------------------------------------------
-- 12. REGIONAL DEPLOYMENT SAFETY
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_deployment_region()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    target_status region_status;
BEGIN
    SELECT status
    INTO target_status
    FROM regions
    WHERE region_id = NEW.region_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Deployment region does not exist';
    END IF;

    IF target_status = 'offline' THEN
        RAISE EXCEPTION 'Deployment blocked: region offline';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_deployment_region
BEFORE INSERT OR UPDATE OF region_id, status
ON deployments
FOR EACH ROW
EXECUTE FUNCTION validate_deployment_region();

-- ------------------------------------------------------------
-- 13. DEPLOYMENT STATE VALIDATION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_deployment_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF OLD.status IN ('deployed', 'rolled_back')
           AND NEW.status <> OLD.status THEN
            RAISE EXCEPTION
                'Terminal deployment states cannot be changed';
        END IF;

        IF NEW.status = 'deployed'
           AND NEW.health_check_passed IS NOT TRUE THEN
            RAISE EXCEPTION
                'Successful health check required';
        END IF;

        IF NEW.status = 'rolled_back'
           AND NULLIF(trim(NEW.rollback_reason), '') IS NULL THEN
            RAISE EXCEPTION
                'Rollback reason required';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_deployment_transition
BEFORE UPDATE ON deployments
FOR EACH ROW
EXECUTE FUNCTION validate_deployment_transition();

-- ------------------------------------------------------------
-- 14. SCALING DECISION FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION calculate_scaling_decision(
    p_service_id BIGINT,
    p_demand NUMERIC
)
RETURNS TABLE (
    previous_replicas INTEGER,
    desired_replicas INTEGER,
    capacity NUMERIC,
    utilization NUMERIC,
    action scaling_action
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_service services%ROWTYPE;
    v_desired INTEGER;
    v_capacity NUMERIC;
    v_utilization NUMERIC;
    v_action scaling_action;
BEGIN
    IF p_demand IS NULL OR p_demand < 0 THEN
        RAISE EXCEPTION 'Demand must be nonnegative';
    END IF;

    SELECT *
    INTO v_service
    FROM services
    WHERE service_id = p_service_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Service not found';
    END IF;

    v_desired := GREATEST(
        v_service.minimum_replicas,
        CEIL(
            p_demand /
            (
                v_service.capacity_per_replica *
                v_service.target_utilization / 100
            )
        )::INTEGER
    );

    v_desired := LEAST(
        v_desired,
        v_service.maximum_replicas
    );

    v_capacity :=
        v_desired * v_service.capacity_per_replica;

    v_utilization := CASE
        WHEN v_capacity = 0 THEN 0
        ELSE p_demand / v_capacity * 100
    END;

    IF p_demand > v_capacity THEN
        v_action := 'saturated';
    ELSIF v_desired > v_service.current_replicas THEN
        v_action := 'scale_out';
    ELSIF v_desired < v_service.current_replicas THEN
        v_action := 'scale_in';
    ELSE
        v_action := 'maintain';
    END IF;

    RETURN QUERY SELECT
        v_service.current_replicas,
        v_desired,
        v_capacity,
        ROUND(v_utilization, 2),
        v_action;
END;
$$;

-- ------------------------------------------------------------
-- 15. ATOMIC SCALING PROCEDURE
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE execute_scaling(
    p_service_id BIGINT,
    p_region_id BIGINT,
    p_demand NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_previous INTEGER;
    v_desired INTEGER;
    v_capacity NUMERIC;
    v_utilization NUMERIC;
    v_action scaling_action;
BEGIN
    SELECT
        previous_replicas,
        desired_replicas,
        capacity,
        utilization,
        action
    INTO
        v_previous,
        v_desired,
        v_capacity,
        v_utilization,
        v_action
    FROM calculate_scaling_decision(
        p_service_id,
        p_demand
    );

    INSERT INTO scaling_decisions (
        service_id,
        action,
        previous_replicas,
        desired_replicas,
        forecast_requests,
        calculated_capacity,
        utilization,
        decision_reason
    )
    VALUES (
        p_service_id,
        v_action,
        v_previous,
        v_desired,
        p_demand,
        v_capacity,
        v_utilization,
        CASE v_action
            WHEN 'scale_out' THEN 'Demand requires additional replicas'
            WHEN 'scale_in' THEN 'Demand permits capacity reduction'
            WHEN 'saturated' THEN 'Maximum provisioned capacity exceeded'
            ELSE 'Existing capacity satisfies target utilization'
        END
    );

    UPDATE services
    SET current_replicas = v_desired
    WHERE service_id = p_service_id;
END;
$$;

-- ------------------------------------------------------------
-- 16. REPORTING VIEW: PRODUCT INFRASTRUCTURE
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW product_infrastructure_overview AS
SELECT
    p.product_code,
    p.product_name,
    s.service_name,
    s.current_replicas,
    s.minimum_replicas,
    s.maximum_replicas,
    s.current_replicas * s.capacity_per_replica
        AS provisioned_capacity,
    s.target_utilization,
    s.critical_service
FROM products p
JOIN services s
    ON s.product_id = p.product_id;

-- ------------------------------------------------------------
-- 17. REPORTING VIEW: RELIABILITY PERFORMANCE
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW service_reliability_report AS
SELECT
    s.service_name,
    r.region_code,
    ro.measured_at,
    ro.total_requests,
    ro.failed_requests,
    CASE
        WHEN ro.total_requests = 0 THEN 100.0
        ELSE ROUND(
            (
                ro.total_requests - ro.failed_requests
            )::NUMERIC / ro.total_requests * 100,
            4
        )
    END AS availability_percent,
    ro.p95_latency_ms
FROM reliability_observations ro
JOIN services s
    ON s.service_id = ro.service_id
JOIN regions r
    ON r.region_id = ro.region_id;

-- ------------------------------------------------------------
-- 18. REPORTING VIEW: BUDGET PERFORMANCE
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW product_budget_report AS
SELECT
    p.product_id,
    p.product_code,
    p.product_name,
    p.monthly_budget,
    p.current_spend,
    COALESCE(SUM(ic.amount), 0) AS recorded_infrastructure_cost,
    p.monthly_budget - p.current_spend
        - COALESCE(SUM(ic.amount), 0) AS remaining_budget
FROM products p
LEFT JOIN infrastructure_costs ic
    ON ic.product_id = p.product_id
GROUP BY
    p.product_id,
    p.product_code,
    p.product_name,
    p.monthly_budget,
    p.current_spend;

-- ------------------------------------------------------------
-- 19. SAMPLE ORGANIZATIONAL DATA
-- ------------------------------------------------------------

INSERT INTO teams(team_name) VALUES
    ('Platform Engineering'),
    ('Site Reliability Engineering'),
    ('Security Engineering'),
    ('Product Management'),
    ('Regional Product Teams'),
    ('Operations Team');

INSERT INTO responsibilities(
    responsibility_code,
    responsibility_name
) VALUES
    ('PRODUCT', 'Product strategy and delivery'),
    ('INFRASTRUCTURE', 'Infrastructure engineering'),
    ('OPERATIONS', 'Operational management'),
    ('SECURITY', 'Security and compliance'),
    ('LOCALIZATION', 'Regional localization'),
    ('RELIABILITY', 'Reliability and SLO management');

INSERT INTO products(
    product_code,
    product_name,
    monthly_budget,
    current_spend
) VALUES
    (
        'GLOBAL-COMMERCE',
        'Global Commerce Platform',
        15000,
        2500
    ),
    (
        'ANALYTICS-SAAS',
        'Enterprise Analytics Platform',
        22000,
        4800
    );

INSERT INTO regions(
    region_code,
    country_name,
    language_code,
    currency_code,
    timezone_name,
    status,
    data_residency_required
) VALUES
    (
        'india',
        'India',
        'en-IN',
        'INR',
        'Asia/Kolkata',
        'active',
        TRUE
    ),
    (
        'europe',
        'Germany',
        'de-DE',
        'EUR',
        'Europe/Berlin',
        'active',
        FALSE
    ),
    (
        'us',
        'United States',
        'en-US',
        'USD',
        'America/New_York',
        'active',
        FALSE
    ),
    (
        'apac-backup',
        'Singapore',
        'en-SG',
        'SGD',
        'Asia/Singapore',
        'degraded',
        FALSE
    );

INSERT INTO team_assignments(
    product_id,
    responsibility_id,
    team_id
)
SELECT
    p.product_id,
    r.responsibility_id,
    t.team_id
FROM products p
CROSS JOIN responsibilities r
JOIN teams t
    ON (
        (r.responsibility_code = 'PRODUCT'
            AND t.team_name = 'Product Management')
        OR
        (r.responsibility_code = 'INFRASTRUCTURE'
            AND t.team_name = 'Platform Engineering')
        OR
        (r.responsibility_code = 'OPERATIONS'
            AND t.team_name = 'Operations Team')
        OR
        (r.responsibility_code = 'SECURITY'
            AND t.team_name = 'Security Engineering')
        OR
        (r.responsibility_code = 'LOCALIZATION'
            AND t.team_name = 'Regional Product Teams')
        OR
        (r.responsibility_code = 'RELIABILITY'
            AND t.team_name = 'Site Reliability Engineering')
    )
WHERE p.product_code = 'GLOBAL-COMMERCE';

INSERT INTO product_regions(
    product_id,
    region_id,
    enabled,
    regional_monthly_budget
)
SELECT
    p.product_id,
    r.region_id,
    TRUE,
    CASE r.region_code
        WHEN 'india' THEN 5000
        WHEN 'europe' THEN 5000
        WHEN 'us' THEN 5000
    END
FROM products p
CROSS JOIN regions r
WHERE p.product_code = 'GLOBAL-COMMERCE'
AND r.region_code IN ('india', 'europe', 'us');

-- ------------------------------------------------------------
-- 20. SERVICE CONFIGURATION
-- ------------------------------------------------------------

INSERT INTO services(
    product_id,
    service_name,
    minimum_replicas,
    current_replicas,
    maximum_replicas,
    capacity_per_replica,
    target_utilization,
    critical_service
)
SELECT
    p.product_id,
    service.service_name,
    service.minimum_replicas,
    service.current_replicas,
    service.maximum_replicas,
    service.capacity_per_replica,
    service.target_utilization,
    service.critical_service
FROM products p
CROSS JOIN (
    VALUES
        ('api', 2, 3, 20, 1000::NUMERIC, 70::NUMERIC, TRUE),
        ('worker', 1, 2, 12, 500::NUMERIC, 70::NUMERIC, FALSE),
        ('database', 2, 2, 8, 1500::NUMERIC, 65::NUMERIC, TRUE)
) AS service(
    service_name,
    minimum_replicas,
    current_replicas,
    maximum_replicas,
    capacity_per_replica,
    target_utilization,
    critical_service
)
WHERE p.product_code = 'GLOBAL-COMMERCE';

-- ------------------------------------------------------------
-- 21. SLO POLICIES
-- ------------------------------------------------------------

INSERT INTO slo_policies(
    product_id,
    service_id,
    availability_target,
    latency_p95_target_ms,
    monthly_error_budget
)
SELECT
    p.product_id,
    s.service_id,
    99.900,
    500,
    0.001
FROM products p
JOIN services s
    ON s.product_id = p.product_id
WHERE p.product_code = 'GLOBAL-COMMERCE';

-- ------------------------------------------------------------
-- 22. DEMAND OBSERVATIONS
-- ------------------------------------------------------------

INSERT INTO demand_observations(
    service_id,
    region_id,
    requests_per_second,
    cpu_utilization,
    memory_utilization
)
SELECT
    s.service_id,
    r.region_id,
    sample.requests,
    sample.cpu,
    sample.memory
FROM services s
JOIN products p
    ON p.product_id = s.product_id
JOIN regions r
    ON r.region_code = 'india'
CROSS JOIN (
    VALUES
        (1200::NUMERIC, 45::NUMERIC, 60::NUMERIC),
        (3500::NUMERIC, 68::NUMERIC, 70::NUMERIC),
        (8500::NUMERIC, 85::NUMERIC, 82::NUMERIC),
        (14000::NUMERIC, 96::NUMERIC, 91::NUMERIC)
) AS sample(requests, cpu, memory)
WHERE p.product_code = 'GLOBAL-COMMERCE'
AND s.service_name = 'api';

-- ------------------------------------------------------------
-- 23. RELIABILITY OBSERVATIONS
-- ------------------------------------------------------------

INSERT INTO reliability_observations(
    service_id,
    region_id,
    total_requests,
    failed_requests,
    p95_latency_ms
)
SELECT
    s.service_id,
    r.region_id,
    100000,
    50,
    220
FROM services s
JOIN products p
    ON p.product_id = s.product_id
JOIN regions r
    ON r.region_code = 'india'
WHERE p.product_code = 'GLOBAL-COMMERCE'
AND s.service_name = 'api';

-- ------------------------------------------------------------
-- 24. INFRASTRUCTURE COST RECORDS
-- ------------------------------------------------------------

INSERT INTO infrastructure_costs(
    product_id,
    service_id,
    region_id,
    billing_period,
    cost_category,
    amount,
    currency_code
)
SELECT
    p.product_id,
    s.service_id,
    r.region_id,
    DATE '2026-12-01',
    'compute',
    1250,
    'INR'
FROM products p
JOIN services s
    ON s.product_id = p.product_id
JOIN regions r
    ON r.region_code = 'india'
WHERE p.product_code = 'GLOBAL-COMMERCE'
AND s.service_name = 'api';

-- ------------------------------------------------------------
-- 25. RETRIEVAL: PRODUCT SERVICE INVENTORY
-- ------------------------------------------------------------

SELECT *
FROM product_infrastructure_overview
ORDER BY product_code, service_name;

-- ------------------------------------------------------------
-- 26. AGGREGATION: REGIONAL DEMAND
-- ------------------------------------------------------------

SELECT
    s.service_name,
    r.region_code,
    COUNT(*) AS observations,
    ROUND(AVG(d.requests_per_second), 2) AS average_demand,
    ROUND(MAX(d.requests_per_second), 2) AS peak_demand,
    ROUND(AVG(d.cpu_utilization), 2) AS average_cpu
FROM demand_observations d
JOIN services s
    ON s.service_id = d.service_id
JOIN regions r
    ON r.region_id = d.region_id
GROUP BY s.service_name, r.region_code
ORDER BY s.service_name, r.region_code;

-- ------------------------------------------------------------
-- 27. VALIDATION: SERVICE CAPACITY
-- ------------------------------------------------------------

SELECT
    service_name,
    current_replicas,
    maximum_replicas,
    current_replicas * capacity_per_replica AS total_capacity,
    target_utilization,
    CASE
        WHEN current_replicas >= maximum_replicas
            THEN 'AT_MAXIMUM'
        WHEN current_replicas <= minimum_replicas
            THEN 'AT_MINIMUM'
        ELSE 'WITHIN_LIMITS'
    END AS capacity_state
FROM services;

-- ------------------------------------------------------------
-- 28. EVALUATION: LATEST SERVICE DEMAND
-- ------------------------------------------------------------

WITH latest_demand AS (
    SELECT DISTINCT ON (service_id)
        service_id,
        requests_per_second,
        observed_at
    FROM demand_observations
    ORDER BY service_id, observed_at DESC
)
SELECT
    s.service_name,
    d.requests_per_second,
    s.current_replicas,
    s.current_replicas * s.capacity_per_replica
        AS provisioned_capacity,
    ROUND(
        d.requests_per_second /
        (
            s.current_replicas * s.capacity_per_replica
        ) * 100,
        2
    ) AS actual_utilization,
    CASE
        WHEN d.requests_per_second >
            s.current_replicas * s.capacity_per_replica
            THEN 'OVER_CAPACITY'
        ELSE 'AVAILABLE'
    END AS capacity_assessment
FROM latest_demand d
JOIN services s
    ON s.service_id = d.service_id;

-- ------------------------------------------------------------
-- 29. WORKFLOW: ATOMIC SCALING EXECUTION
-- ------------------------------------------------------------

DO $$
DECLARE
    v_service_id BIGINT;
BEGIN
    SELECT s.service_id
    INTO v_service_id
    FROM services s
    JOIN products p
        ON p.product_id = s.product_id
    WHERE p.product_code = 'GLOBAL-COMMERCE'
    AND s.service_name = 'api';

    IF v_service_id IS NULL THEN
        RAISE EXCEPTION 'API service not found';
    END IF;

    CALL execute_scaling(v_service_id, NULL, 8500);
END;
$$;

-- ------------------------------------------------------------
-- 30. RETRIEVAL: SCALING HISTORY
-- ------------------------------------------------------------

SELECT
    sd.decision_id,
    s.service_name,
    sd.action,
    sd.previous_replicas,
    sd.desired_replicas,
    sd.forecast_requests,
    sd.calculated_capacity,
    sd.utilization,
    sd.decision_reason,
    sd.decided_at
FROM scaling_decisions sd
JOIN services s
    ON s.service_id = sd.service_id
ORDER BY sd.decided_at DESC;

-- ------------------------------------------------------------
-- 31. EVALUATION: RELIABILITY AGAINST SLO
-- ------------------------------------------------------------

SELECT
    s.service_name,
    ro.region_id,
    ro.total_requests,
    ro.failed_requests,
    ROUND(
        (
            ro.total_requests - ro.failed_requests
        )::NUMERIC /
        NULLIF(ro.total_requests, 0) * 100,
        4
    ) AS availability_percent,
    ro.p95_latency_ms,
    sp.availability_target,
    sp.latency_p95_target_ms,
    CASE
        WHEN ro.total_requests = 0 THEN 'NO_DATA'
        WHEN (
            (ro.total_requests - ro.failed_requests)::NUMERIC /
            ro.total_requests * 100
        ) < sp.availability_target THEN 'AVAILABILITY_BREACH'
        WHEN ro.p95_latency_ms > sp.latency_p95_target_ms
            THEN 'LATENCY_BREACH'
        ELSE 'HEALTHY'
    END AS slo_state
FROM reliability_observations ro
JOIN services s
    ON s.service_id = ro.service_id
JOIN slo_policies sp
    ON sp.service_id = s.service_id
WHERE sp.enabled = TRUE;

-- ------------------------------------------------------------
-- 32. REPORTING: COST AND BUDGET
-- ------------------------------------------------------------

SELECT
    product_code,
    product_name,
    monthly_budget,
    current_spend,
    recorded_infrastructure_cost,
    remaining_budget
FROM product_budget_report
ORDER BY product_code;

-- ------------------------------------------------------------
-- 33. ELIGIBILITY: REGIONAL DEPLOYMENT
-- ------------------------------------------------------------

SELECT
    p.product_name,
    s.service_name,
    r.region_code,
    r.status,
    pr.enabled,
    r.data_residency_required,
    CASE
        WHEN pr.enabled = FALSE THEN 'NOT_ENABLED'
        WHEN r.status = 'offline' THEN 'BLOCKED'
        WHEN r.status = 'degraded' THEN 'REQUIRES_REVIEW'
        ELSE 'ELIGIBLE'
    END AS deployment_eligibility
FROM product_regions pr
JOIN products p
    ON p.product_id = pr.product_id
JOIN regions r
    ON r.region_id = pr.region_id
JOIN services s
    ON s.product_id = p.product_id
WHERE p.product_code = 'GLOBAL-COMMERCE'
ORDER BY r.region_code, s.service_name;

-- ------------------------------------------------------------
-- 34. FAILURE CASE: INVALID REPLICA CONFIGURATION
-- ------------------------------------------------------------
-- Execute separately to observe constraint enforcement.
-- UPDATE services SET current_replicas = 999
-- WHERE service_name = 'api';

-- ------------------------------------------------------------
-- 35. FAILURE CASE: OFFLINE REGIONAL DEPLOYMENT
-- ------------------------------------------------------------
-- The deployment trigger rejects new deployments into offline regions.
-- UPDATE regions SET status = 'offline'
-- WHERE region_code = 'india';

-- ------------------------------------------------------------
-- 36. INCIDENT REPORT
-- ------------------------------------------------------------

SELECT
    i.incident_id,
    p.product_name,
    s.service_name,
    i.severity,
    i.title,
    t.team_name,
    i.detected_at,
    i.resolved_at
FROM incidents i
JOIN products p
    ON p.product_id = i.product_id
LEFT JOIN services s
    ON s.service_id = i.service_id
LEFT JOIN teams t
    ON t.team_id = i.assigned_team_id
WHERE i.resolved_at IS NULL
ORDER BY
    CASE i.severity
        WHEN 'critical' THEN 1
        WHEN 'high' THEN 2
        WHEN 'medium' THEN 3
        ELSE 4
    END,
    i.detected_at;

-- ------------------------------------------------------------
-- 37. TRANSACTIONAL INTEGRITY
-- ------------------------------------------------------------
-- The demonstration data and schema are committed together.
-- Operational scaling calls should execute inside transactions.
-- SELECT FOR UPDATE in calculate_scaling_decision prevents
-- concurrent scaling decisions from overwriting one another.

COMMIT;
