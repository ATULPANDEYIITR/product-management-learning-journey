-- ============================================================
-- PLATFORM PRODUCTS
-- PostgreSQL 15+
--
-- Domain:
--   Platforms
--   Ecosystems
--   API products and versions
--   Developers and organizations
--   Applications and requested scopes
--   API subscriptions and pricing
--   Credentials
--   API usage and quota enforcement
--   Marketplace participants
--   Provider-consumer network effects
--   Audit events and platform reporting
--
-- Execute using:
--   psql -v ON_ERROR_STOP=1 -d platform_products -f platform.sql
--
-- The script is repeatable and recreates its dedicated schema.
-- ============================================================

BEGIN;

DROP SCHEMA IF EXISTS platform_ecosystem CASCADE;

CREATE SCHEMA platform_ecosystem;

SET search_path TO platform_ecosystem, public;

-- ============================================================
-- 1. DOMAIN TYPES
-- ============================================================

CREATE TYPE platform_status AS ENUM (
    'active',
    'maintenance',
    'suspended'
);

CREATE TYPE developer_status AS ENUM (
    'pending',
    'verified',
    'suspended'
);

CREATE TYPE application_status AS ENUM (
    'draft',
    'submitted',
    'approved',
    'rejected',
    'suspended'
);

CREATE TYPE subscription_status AS ENUM (
    'active',
    'expired',
    'cancelled'
);

CREATE TYPE participant_role AS ENUM (
    'provider',
    'consumer',
    'both'
);

CREATE TYPE api_usage_status AS ENUM (
    'accepted',
    'rejected',
    'quota_exceeded',
    'unauthorized',
    'failed'
);

CREATE TYPE marketplace_listing_status AS ENUM (
    'draft',
    'published',
    'suspended',
    'retired'
);

-- ============================================================
-- 2. ORGANIZATIONS AND PLATFORMS
-- ============================================================

CREATE TABLE organizations (
    organization_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_name VARCHAR(200) NOT NULL,
    registration_email VARCHAR(254) NOT NULL UNIQUE,
    verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT organization_name_nonempty
        CHECK (LENGTH(BTRIM(organization_name)) > 0),

    CONSTRAINT organization_email_format
        CHECK (registration_email ~
            '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$')
);

CREATE TABLE platforms (
    platform_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    platform_name VARCHAR(200) NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    status platform_status NOT NULL DEFAULT 'active',
    global_monthly_quota BIGINT NOT NULL DEFAULT 1000000,
    global_usage BIGINT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT platform_name_unique
        UNIQUE (organization_id, platform_name),

    CONSTRAINT platform_quota_positive
        CHECK (global_monthly_quota > 0),

    CONSTRAINT platform_usage_valid
        CHECK (
            global_usage >= 0
            AND global_usage <= global_monthly_quota
        )
);

-- ============================================================
-- 3. API PRODUCT CATALOG
-- ============================================================

CREATE TABLE api_products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    platform_id BIGINT NOT NULL
        REFERENCES platforms(platform_id),
    product_name VARCHAR(200) NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    product_status marketplace_listing_status
        NOT NULL DEFAULT 'draft',
    current_version VARCHAR(30) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT api_product_unique
        UNIQUE (platform_id, product_name),

    CONSTRAINT product_version_nonempty
        CHECK (LENGTH(BTRIM(current_version)) > 0)
);

CREATE TABLE api_versions (
    version_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES api_products(product_id) ON DELETE CASCADE,
    version_number VARCHAR(30) NOT NULL,
    release_status VARCHAR(20) NOT NULL DEFAULT 'active',
    released_at TIMESTAMPTZ,

    CONSTRAINT api_version_unique
        UNIQUE (product_id, version_number),

    CONSTRAINT api_release_status_valid
        CHECK (release_status IN (
            'development',
            'active',
            'deprecated',
            'retired'
        ))
);

CREATE TABLE api_endpoints (
    endpoint_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    version_id BIGINT NOT NULL
        REFERENCES api_versions(version_id) ON DELETE CASCADE,
    endpoint_path VARCHAR(500) NOT NULL,
    http_method VARCHAR(10) NOT NULL,
    required_scope VARCHAR(100) NOT NULL,
    quota_cost BIGINT NOT NULL DEFAULT 1,
    active BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT endpoint_unique
        UNIQUE (version_id, endpoint_path, http_method),

    CONSTRAINT endpoint_path_valid
        CHECK (LEFT(endpoint_path, 1) = '/'),

    CONSTRAINT http_method_valid
        CHECK (http_method IN (
            'GET', 'POST', 'PUT', 'PATCH', 'DELETE'
        )),

    CONSTRAINT endpoint_cost_positive
        CHECK (quota_cost > 0)
);

CREATE INDEX idx_api_endpoints_version_active
    ON api_endpoints(version_id, active);

-- ============================================================
-- 4. DEVELOPERS
-- ============================================================

CREATE TABLE developers (
    developer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    developer_email VARCHAR(254) NOT NULL UNIQUE,
    full_name VARCHAR(150) NOT NULL,
    status developer_status NOT NULL DEFAULT 'pending',
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT developer_email_format
        CHECK (developer_email ~
            '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$')
);

CREATE INDEX idx_developers_organization
    ON developers(organization_id);

CREATE INDEX idx_developers_status
    ON developers(status);

-- ============================================================
-- 5. APPLICATIONS
-- ============================================================

CREATE TABLE applications (
    application_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    developer_id BIGINT NOT NULL
        REFERENCES developers(developer_id),
    product_id BIGINT NOT NULL
        REFERENCES api_products(product_id),
    application_name VARCHAR(200) NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    status application_status NOT NULL DEFAULT 'draft',
    submitted_at TIMESTAMPTZ,
    reviewed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT application_name_nonempty
        CHECK (LENGTH(BTRIM(application_name)) > 0),

    CONSTRAINT application_review_order
        CHECK (
            reviewed_at IS NULL
            OR submitted_at IS NOT NULL
        )
);

CREATE INDEX idx_applications_developer
    ON applications(developer_id);

CREATE INDEX idx_applications_product_status
    ON applications(product_id, status);

CREATE INDEX idx_applications_submitted
    ON applications(submitted_at DESC);

-- ============================================================
-- 6. API SCOPE REQUESTS AND APPROVALS
-- ============================================================

CREATE TABLE api_scopes (
    scope_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES api_products(product_id) ON DELETE CASCADE,
    scope_name VARCHAR(100) NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    sensitive BOOLEAN NOT NULL DEFAULT FALSE,

    CONSTRAINT product_scope_unique
        UNIQUE (product_id, scope_name)
);

CREATE TABLE application_scope_requests (
    application_id BIGINT NOT NULL
        REFERENCES applications(application_id) ON DELETE CASCADE,
    scope_id BIGINT NOT NULL
        REFERENCES api_scopes(scope_id),
    requested BOOLEAN NOT NULL DEFAULT TRUE,
    approved BOOLEAN NOT NULL DEFAULT FALSE,
    reviewed_at TIMESTAMPTZ,

    PRIMARY KEY (application_id, scope_id),

    CONSTRAINT approved_requires_request
        CHECK (NOT approved OR requested)
);

-- ============================================================
-- 7. APPLICATION REVIEW DECISIONS
-- ============================================================

CREATE TABLE application_reviews (
    review_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    application_id BIGINT NOT NULL
        REFERENCES applications(application_id) ON DELETE CASCADE,
    reviewer_developer_id BIGINT
        REFERENCES developers(developer_id),
    decision VARCHAR(20) NOT NULL,
    review_comment TEXT NOT NULL DEFAULT '',
    reviewed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT application_decision_valid
        CHECK (decision IN ('approved', 'rejected', 'changes_requested'))
);

CREATE INDEX idx_application_reviews_application
    ON application_reviews(application_id, reviewed_at DESC);

-- ============================================================
-- 8. SUBSCRIPTIONS AND COMMERCIAL PLANS
-- ============================================================

CREATE TABLE subscription_plans (
    plan_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    platform_id BIGINT NOT NULL
        REFERENCES platforms(platform_id),
    plan_name VARCHAR(100) NOT NULL,
    monthly_quota BIGINT NOT NULL,
    price_per_thousand NUMERIC(12, 4) NOT NULL DEFAULT 0,
    monthly_base_price NUMERIC(12, 2) NOT NULL DEFAULT 0,
    active BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT subscription_plan_unique
        UNIQUE (platform_id, plan_name),

    CONSTRAINT plan_quota_positive
        CHECK (monthly_quota > 0),

    CONSTRAINT plan_price_nonnegative
        CHECK (
            price_per_thousand >= 0
            AND monthly_base_price >= 0
        )
);

CREATE TABLE subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    application_id BIGINT NOT NULL
        REFERENCES applications(application_id),
    plan_id BIGINT NOT NULL
        REFERENCES subscription_plans(plan_id),
    status subscription_status NOT NULL DEFAULT 'active',
    quota_limit BIGINT NOT NULL,
    usage_count BIGINT NOT NULL DEFAULT 0,
    billing_period_start DATE NOT NULL DEFAULT CURRENT_DATE,
    billing_period_end DATE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT subscription_quota_positive
        CHECK (quota_limit > 0),

    CONSTRAINT subscription_usage_valid
        CHECK (
            usage_count >= 0
            AND usage_count <= quota_limit
        ),

    CONSTRAINT subscription_period_valid
        CHECK (billing_period_end > billing_period_start)
);

CREATE UNIQUE INDEX idx_one_active_subscription_per_application
    ON subscriptions(application_id)
    WHERE status = 'active';

CREATE INDEX idx_subscriptions_plan_status
    ON subscriptions(plan_id, status);

-- ============================================================
-- 9. API CREDENTIALS
-- ============================================================

CREATE TABLE api_credentials (
    credential_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscription_id BIGINT NOT NULL
        REFERENCES subscriptions(subscription_id),
    token_hash VARCHAR(128) NOT NULL UNIQUE,
    issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    revoked_at TIMESTAMPTZ,

    CONSTRAINT credential_expiry_valid
        CHECK (
            expires_at IS NULL
            OR expires_at > issued_at
        )
);

CREATE INDEX idx_credentials_subscription
    ON api_credentials(subscription_id);

-- ============================================================
-- 10. MARKETPLACE PARTICIPANTS
-- ============================================================

CREATE TABLE marketplace_participants (
    participant_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    platform_id BIGINT NOT NULL
        REFERENCES platforms(platform_id),
    organization_id BIGINT NOT NULL
        REFERENCES organizations(organization_id),
    role participant_role NOT NULL,
    quality_score NUMERIC(4, 3) NOT NULL DEFAULT 1.000,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT participant_quality_valid
        CHECK (quality_score BETWEEN 0 AND 1),

    CONSTRAINT participant_unique
        UNIQUE (platform_id, organization_id)
);

CREATE INDEX idx_participants_platform_role
    ON marketplace_participants(platform_id, role)
    WHERE active = TRUE;

-- ============================================================
-- 11. MARKETPLACE LISTINGS
-- ============================================================

CREATE TABLE marketplace_listings (
    listing_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    participant_id BIGINT NOT NULL
        REFERENCES marketplace_participants(participant_id),
    product_id BIGINT NOT NULL
        REFERENCES api_products(product_id),
    listing_title VARCHAR(200) NOT NULL,
    listing_status marketplace_listing_status
        NOT NULL DEFAULT 'draft',
    listed_at TIMESTAMPTZ,

    CONSTRAINT participant_product_listing_unique
        UNIQUE (participant_id, product_id)
);

CREATE INDEX idx_marketplace_listings_product
    ON marketplace_listings(product_id, listing_status);

-- ============================================================
-- 12. API USAGE LEDGER
-- ============================================================

CREATE TABLE api_usage (
    usage_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscription_id BIGINT NOT NULL
        REFERENCES subscriptions(subscription_id),
    endpoint_id BIGINT NOT NULL
        REFERENCES api_endpoints(endpoint_id),
    idempotency_key VARCHAR(120),
    request_id UUID NOT NULL DEFAULT gen_random_uuid(),
    usage_units BIGINT NOT NULL,
    status api_usage_status NOT NULL,
    estimated_charge NUMERIC(14, 6) NOT NULL DEFAULT 0,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT usage_units_positive
        CHECK (usage_units > 0),

    CONSTRAINT estimated_charge_nonnegative
        CHECK (estimated_charge >= 0),

    CONSTRAINT usage_idempotency_unique
        UNIQUE (subscription_id, idempotency_key)
);

CREATE INDEX idx_api_usage_subscription_time
    ON api_usage(subscription_id, occurred_at DESC);

CREATE INDEX idx_api_usage_endpoint_time
    ON api_usage(endpoint_id, occurred_at DESC);

CREATE INDEX idx_api_usage_status
    ON api_usage(status, occurred_at DESC);

-- ============================================================
-- 13. AUDIT EVENTS
-- ============================================================

CREATE TABLE audit_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    platform_id BIGINT
        REFERENCES platforms(platform_id),
    entity_type VARCHAR(50) NOT NULL,
    entity_id BIGINT,
    event_type VARCHAR(100) NOT NULL,
    actor VARCHAR(150) NOT NULL,
    event_details JSONB NOT NULL DEFAULT '{}'::JSONB,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_platform_time
    ON audit_events(platform_id, occurred_at DESC);

CREATE INDEX idx_audit_details
    ON audit_events USING GIN(event_details);

-- ============================================================
-- 14. APPLICATION APPROVAL TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION validate_application_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_verified BOOLEAN;
    v_same_platform BOOLEAN;
    v_scope_count INTEGER;
    v_approved_count INTEGER;
BEGIN
    IF NEW.status = 'submitted'
       AND OLD.status = 'draft' THEN

        SELECT status = 'verified'
        INTO v_verified
        FROM developers
        WHERE developer_id = NEW.developer_id;

        IF NOT COALESCE(v_verified, FALSE) THEN
            RAISE EXCEPTION
                'Developer must be verified before submission';
        END IF;

        NEW.submitted_at := COALESCE(NEW.submitted_at, NOW());
    END IF;

    IF NEW.status = 'approved'
       AND OLD.status = 'submitted' THEN

        SELECT
            COUNT(*),
            COUNT(*) FILTER (WHERE approved = TRUE)
        INTO v_scope_count, v_approved_count
        FROM application_scope_requests
        WHERE application_id = NEW.application_id
          AND requested = TRUE;

        IF v_scope_count = 0 OR v_approved_count = 0 THEN
            RAISE EXCEPTION
                'At least one requested API scope must be approved';
        END IF;

        SELECT
            ap.product_id = NEW.product_id
        INTO v_same_platform
        FROM api_products ap
        JOIN developers d
          ON d.developer_id = NEW.developer_id
        WHERE ap.product_id = NEW.product_id;

        IF NOT COALESCE(v_same_platform, FALSE) THEN
            RAISE EXCEPTION
                'Application product validation failed';
        END IF;

        NEW.reviewed_at := NOW();
    END IF;

    IF NEW.status = 'rejected'
       AND OLD.status = 'submitted' THEN
        NEW.reviewed_at := NOW();
    END IF;

    IF NEW.status = 'submitted'
       AND OLD.status <> 'draft' THEN
        RAISE EXCEPTION 'Invalid application submission transition';
    END IF;

    IF NEW.status = 'approved'
       AND OLD.status <> 'submitted' THEN
        RAISE EXCEPTION 'Only submitted applications can be approved';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_application_transition
BEFORE UPDATE OF status ON applications
FOR EACH ROW
EXECUTE FUNCTION validate_application_transition();

-- ============================================================
-- 15. API USAGE ACCOUNTING FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION record_api_usage(
    p_subscription_id BIGINT,
    p_endpoint_id BIGINT,
    p_idempotency_key VARCHAR(120)
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_usage_id BIGINT;
    v_application_id BIGINT;
    v_product_id BIGINT;
    v_platform_id BIGINT;
    v_quota_cost BIGINT;
    v_subscription_usage BIGINT;
    v_subscription_quota BIGINT;
    v_global_usage BIGINT;
    v_global_quota BIGINT;
    v_price NUMERIC(12, 4);
    v_charge NUMERIC(14, 6);
    v_platform_status platform_status;
    v_subscription_status subscription_status;
BEGIN
    IF p_subscription_id IS NULL OR p_endpoint_id IS NULL THEN
        RAISE EXCEPTION 'Subscription and endpoint are required';
    END IF;

    -- Lock subscription first. This serializes quota consumption
    -- by concurrent requests using the same subscription.
    SELECT
        s.application_id,
        s.usage_count,
        s.quota_limit,
        s.status,
        p.price_per_thousand,
        a.product_id,
        ap.platform_id
    INTO
        v_application_id,
        v_subscription_usage,
        v_subscription_quota,
        v_subscription_status,
        v_price,
        v_product_id,
        v_platform_id
    FROM subscriptions s
    JOIN subscription_plans p
      ON p.plan_id = s.plan_id
    JOIN applications a
      ON a.application_id = s.application_id
    JOIN api_products ap
      ON ap.product_id = a.product_id
    WHERE s.subscription_id = p_subscription_id
    FOR UPDATE OF s;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unknown subscription';
    END IF;

    IF v_subscription_status <> 'active' THEN
        RAISE EXCEPTION 'Subscription is not active';
    END IF;

    -- Lock platform row to prevent concurrent global quota overspend.
    SELECT
        global_usage,
        global_monthly_quota,
        status
    INTO
        v_global_usage,
        v_global_quota,
        v_platform_status
    FROM platforms
    WHERE platform_id = v_platform_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Platform not found';
    END IF;

    IF v_platform_status <> 'active' THEN
        RAISE EXCEPTION 'Platform is unavailable';
    END IF;

    -- Application approval is a separate governance decision.
    IF NOT EXISTS (
        SELECT 1
        FROM applications
        WHERE application_id = v_application_id
          AND status = 'approved'
    ) THEN
        RAISE EXCEPTION 'Application is not approved';
    END IF;

    SELECT
        ae.quota_cost,
        ap.product_id
    INTO
        v_quota_cost,
        v_product_id
    FROM api_endpoints ae
    JOIN api_versions av
      ON av.version_id = ae.version_id
    JOIN api_products ap
      ON ap.product_id = av.product_id
    WHERE ae.endpoint_id = p_endpoint_id
      AND ae.active = TRUE
      AND av.release_status = 'active'
      AND ap.product_id = v_product_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Endpoint is unavailable or unauthorized';
    END IF;

    IF v_subscription_usage + v_quota_cost > v_subscription_quota THEN
        RAISE EXCEPTION 'Subscription quota exceeded';
    END IF;

    IF v_global_usage + v_quota_cost > v_global_quota THEN
        RAISE EXCEPTION 'Platform global quota exceeded';
    END IF;

    -- Existing idempotent requests are returned without double billing.
    IF p_idempotency_key IS NOT NULL THEN
        SELECT usage_id
        INTO v_usage_id
        FROM api_usage
        WHERE subscription_id = p_subscription_id
          AND idempotency_key = p_idempotency_key;

        IF FOUND THEN
            RETURN v_usage_id;
        END IF;
    END IF;

    v_charge := v_quota_cost * v_price / 1000;

    UPDATE subscriptions
    SET usage_count = usage_count + v_quota_cost
    WHERE subscription_id = p_subscription_id;

    UPDATE platforms
    SET global_usage = global_usage + v_quota_cost
    WHERE platform_id = v_platform_id;

    INSERT INTO api_usage (
        subscription_id,
        endpoint_id,
        idempotency_key,
        usage_units,
        status,
        estimated_charge
    )
    VALUES (
        p_subscription_id,
        p_endpoint_id,
        p_idempotency_key,
        v_quota_cost,
        'accepted',
        v_charge
    )
    RETURNING usage_id INTO v_usage_id;

    INSERT INTO audit_events (
        platform_id,
        entity_type,
        entity_id,
        event_type,
        actor,
        event_details
    )
    VALUES (
        v_platform_id,
        'subscription',
        p_subscription_id,
        'API_USAGE_ACCEPTED',
        'api_gateway',
        jsonb_build_object(
            'endpoint_id', p_endpoint_id,
            'quota_cost', v_quota_cost,
            'charge', v_charge
        )
    );

    RETURN v_usage_id;
END;
$$;

-- ============================================================
-- 16. NETWORK EFFECTS FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_network_metrics(
    p_platform_id BIGINT
)
RETURNS TABLE (
    provider_count BIGINT,
    consumer_count BIGINT,
    direct_network_value NUMERIC,
    cross_side_value NUMERIC,
    quality_adjusted_value NUMERIC
)
LANGUAGE SQL
STABLE
AS $$
    WITH participant_counts AS (
        SELECT
            COUNT(*) FILTER (
                WHERE role IN ('provider', 'both')
            ) AS providers,
            COUNT(*) FILTER (
                WHERE role IN ('consumer', 'both')
            ) AS consumers,
            AVG(quality_score) FILTER (
                WHERE role IN ('provider', 'both')
            ) AS provider_quality,
            AVG(quality_score) FILTER (
                WHERE role IN ('consumer', 'both')
            ) AS consumer_quality
        FROM marketplace_participants
        WHERE platform_id = p_platform_id
          AND active = TRUE
    )
    SELECT
        providers,
        consumers,
        (
            providers::NUMERIC * GREATEST(providers - 1, 0) / 2
            +
            consumers::NUMERIC * GREATEST(consumers - 1, 0) / 2
        ),
        providers::NUMERIC * consumers,
        (
            providers::NUMERIC * consumers
            *
            CASE
                WHEN providers > 0 AND consumers > 0
                THEN (
                    COALESCE(provider_quality, 0)
                    +
                    COALESCE(consumer_quality, 0)
                ) / 2
                ELSE 0
            END
        )
    FROM participant_counts;
$$;

-- ============================================================
-- 17. PLATFORM REPORTING VIEW
-- ============================================================

CREATE OR REPLACE VIEW platform_product_report AS
SELECT
    p.platform_id,
    p.platform_name,
    p.status,
    COUNT(DISTINCT ap.product_id) AS products,
    COUNT(DISTINCT d.developer_id) AS developers,
    COUNT(DISTINCT a.application_id) AS applications,
    COUNT(DISTINCT a.application_id)
        FILTER (WHERE a.status = 'approved') AS approved_applications,
    COALESCE(SUM(s.usage_count), 0) AS subscription_usage,
    COALESCE(SUM(s.quota_limit), 0) AS subscription_quota
FROM platforms p
LEFT JOIN api_products ap
    ON ap.platform_id = p.platform_id
LEFT JOIN applications a
    ON a.product_id = ap.product_id
LEFT JOIN developers d
    ON d.developer_id = a.developer_id
LEFT JOIN subscriptions s
    ON s.application_id = a.application_id
GROUP BY
    p.platform_id,
    p.platform_name,
    p.status;

-- ============================================================
-- 18. COMMERCIAL REVENUE VIEW
-- ============================================================

CREATE OR REPLACE VIEW platform_revenue_report AS
SELECT
    ap.platform_id,
    p.platform_name,
    COALESCE(SUM(au.estimated_charge), 0) AS api_revenue,
    COALESCE(SUM(DISTINCT sp.monthly_base_price), 0)
        AS distinct_plan_base_price,
    COUNT(DISTINCT s.subscription_id) AS subscriptions
FROM platforms p
JOIN api_products ap
    ON ap.platform_id = p.platform_id
LEFT JOIN applications a
    ON a.product_id = ap.product_id
LEFT JOIN subscriptions s
    ON s.application_id = a.application_id
LEFT JOIN subscription_plans sp
    ON sp.plan_id = s.plan_id
LEFT JOIN api_usage au
    ON au.subscription_id = s.subscription_id
GROUP BY ap.platform_id, p.platform_name;

-- ============================================================
-- 19. SAMPLE DATA
-- ============================================================

INSERT INTO organizations (
    organization_name,
    registration_email,
    verified
)
VALUES
(
    'Enterprise Platform Corporation',
    'platform@enterprise.example',
    TRUE
),
(
    'Acme Technologies',
    'admin@acme.example',
    TRUE
),
(
    'Global Supply Network',
    'admin@supply.example',
    TRUE
),
(
    'Retail Analytics Group',
    'admin@retail.example',
    TRUE
),
(
    'Unverified Integration Labs',
    'admin@unverified.example',
    FALSE
);

INSERT INTO platforms (
    organization_id,
    platform_name,
    description,
    global_monthly_quota
)
SELECT
    organization_id,
    'Enterprise API Marketplace',
    'Multi-sided enterprise API ecosystem',
    1000000
FROM organizations
WHERE organization_name = 'Enterprise Platform Corporation';

INSERT INTO api_products (
    platform_id,
    product_name,
    description,
    current_version,
    product_status
)
SELECT
    platform_id,
    'Commerce API',
    'Catalog and order integration services',
    'v1',
    'published'
FROM platforms;

INSERT INTO api_versions (
    product_id,
    version_number,
    release_status,
    released_at
)
SELECT
    product_id,
    'v1',
    'active',
    NOW()
FROM api_products;

INSERT INTO api_endpoints (
    version_id,
    endpoint_path,
    http_method,
    required_scope,
    quota_cost
)
SELECT
    version_id,
    '/catalog',
    'GET',
    'catalog:read',
    1
FROM api_versions;

INSERT INTO api_endpoints (
    version_id,
    endpoint_path,
    http_method,
    required_scope,
    quota_cost
)
SELECT
    version_id,
    '/orders',
    'POST',
    'orders:write',
    3
FROM api_versions;

INSERT INTO api_scopes (
    product_id,
    scope_name,
    description,
    sensitive
)
SELECT
    product_id,
    'catalog:read',
    'Read product catalog',
    FALSE
FROM api_products;

INSERT INTO api_scopes (
    product_id,
    scope_name,
    description,
    sensitive
)
SELECT
    product_id,
    'orders:write',
    'Create customer orders',
    TRUE
FROM api_products;

INSERT INTO developers (
    organization_id,
    developer_email,
    full_name,
    status,
    verified_at
)
SELECT
    organization_id,
    'developer@acme.example',
    'Acme API Developer',
    'verified',
    NOW()
FROM organizations
WHERE organization_name = 'Acme Technologies';

INSERT INTO developers (
    organization_id,
    developer_email,
    full_name,
    status
)
SELECT
    organization_id,
    'developer@unverified.example',
    'Unverified Developer',
    'pending'
FROM organizations
WHERE organization_name = 'Unverified Integration Labs';

INSERT INTO applications (
    developer_id,
    product_id,
    application_name,
    description,
    status,
    submitted_at,
    reviewed_at
)
SELECT
    d.developer_id,
    ap.product_id,
    'Acme Commerce Connector',
    'Inventory and commerce integration',
    'approved',
    NOW() - INTERVAL '2 days',
    NOW() - INTERVAL '1 day'
FROM developers d
CROSS JOIN api_products ap
WHERE d.developer_email = 'developer@acme.example';

INSERT INTO application_scope_requests (
    application_id,
    scope_id,
    requested,
    approved,
    reviewed_at
)
SELECT
    a.application_id,
    s.scope_id,
    TRUE,
    s.scope_name = 'catalog:read',
    NOW()
FROM applications a
CROSS JOIN api_scopes s
WHERE a.application_name = 'Acme Commerce Connector';

INSERT INTO application_reviews (
    application_id,
    decision,
    review_comment
)
SELECT
    application_id,
    'approved',
    'Read-only catalog access approved; order creation requires a separate review.'
FROM applications
WHERE application_name = 'Acme Commerce Connector';

INSERT INTO subscription_plans (
    platform_id,
    plan_name,
    monthly_quota,
    price_per_thousand,
    monthly_base_price
)
SELECT
    platform_id,
    'Enterprise',
    100000,
    2.50,
    499.00
FROM platforms;

INSERT INTO subscriptions (
    application_id,
    plan_id,
    status,
    quota_limit,
    usage_count,
    billing_period_start,
    billing_period_end
)
SELECT
    a.application_id,
    sp.plan_id,
    'active',
    100000,
    0,
    CURRENT_DATE,
    CURRENT_DATE + INTERVAL '1 month'
FROM applications a
CROSS JOIN subscription_plans sp
WHERE a.application_name = 'Acme Commerce Connector';

INSERT INTO api_credentials (
    subscription_id,
    token_hash,
    expires_at
)
SELECT
    subscription_id,
    'sha256_demo_hash_acme_001',
    NOW() + INTERVAL '90 days'
FROM subscriptions;

INSERT INTO marketplace_participants (
    platform_id,
    organization_id,
    role,
    quality_score
)
SELECT
    p.platform_id,
    o.organization_id,
    'provider',
    0.950
FROM platforms p
CROSS JOIN organizations o
WHERE o.organization_name = 'Acme Technologies';

INSERT INTO marketplace_participants (
    platform_id,
    organization_id,
    role,
    quality_score
)
SELECT
    p.platform_id,
    o.organization_id,
    'provider',
    0.900
FROM platforms p
CROSS JOIN organizations o
WHERE o.organization_name = 'Global Supply Network';

INSERT INTO marketplace_participants (
    platform_id,
    organization_id,
    role,
    quality_score
)
SELECT
    p.platform_id,
    o.organization_id,
    'consumer',
    0.920
FROM platforms p
CROSS JOIN organizations o
WHERE o.organization_name = 'Retail Analytics Group';

INSERT INTO marketplace_listings (
    participant_id,
    product_id,
    listing_title,
    listing_status,
    listed_at
)
SELECT
    mp.participant_id,
    ap.product_id,
    'Commerce Integration Service',
    'published',
    NOW()
FROM marketplace_participants mp
CROSS JOIN api_products ap
JOIN organizations o
    ON o.organization_id = mp.organization_id
WHERE o.organization_name = 'Global Supply Network';

COMMIT;

-- ============================================================
-- 20. APPLICATION AND API RETRIEVAL
-- ============================================================

SELECT
    a.application_id,
    a.application_name,
    a.status,
    d.developer_email,
    ap.product_name,
    ap.current_version
FROM applications a
JOIN developers d
    ON d.developer_id = a.developer_id
JOIN api_products ap
    ON ap.product_id = a.product_id
ORDER BY a.created_at DESC;

-- ============================================================
-- 21. APPROVED SCOPE RETRIEVAL
-- ============================================================

SELECT
    a.application_name,
    s.scope_name,
    s.sensitive,
    r.approved
FROM application_scope_requests r
JOIN applications a
    ON a.application_id = r.application_id
JOIN api_scopes s
    ON s.scope_id = r.scope_id
WHERE a.status = 'approved'
ORDER BY a.application_id, s.scope_name;

-- ============================================================
-- 22. API USAGE TRANSACTION
-- ============================================================

-- The function uses row locks to protect concurrent quota updates.
-- The unique idempotency constraint prevents duplicate billing.

BEGIN;

SELECT record_api_usage(
    (
        SELECT subscription_id
        FROM subscriptions
        LIMIT 1
    ),
    (
        SELECT endpoint_id
        FROM api_endpoints
        WHERE endpoint_path = '/catalog'
        LIMIT 1
    ),
    'catalog-request-000001'
);

COMMIT;

-- ============================================================
-- 23. ELIGIBILITY AND QUOTA EVALUATION
-- ============================================================

SELECT
    s.subscription_id,
    a.application_name,
    a.status AS application_status,
    s.status AS subscription_status,
    s.usage_count,
    s.quota_limit,
    s.quota_limit - s.usage_count AS remaining_quota,
    CASE
        WHEN a.status <> 'approved'
            THEN 'APPLICATION_NOT_APPROVED'
        WHEN s.status <> 'active'
            THEN 'SUBSCRIPTION_INACTIVE'
        WHEN s.usage_count >= s.quota_limit
            THEN 'QUOTA_EXHAUSTED'
        ELSE 'ELIGIBLE'
    END AS eligibility
FROM subscriptions s
JOIN applications a
    ON a.application_id = s.application_id;

-- ============================================================
-- 24. NETWORK EFFECT ANALYSIS
-- ============================================================

SELECT *
FROM calculate_network_metrics(
    (SELECT platform_id FROM platforms LIMIT 1)
);

-- ============================================================
-- 25. MARKETPLACE SUPPLY AND DEMAND
-- ============================================================

SELECT
    ap.product_name,
    COUNT(DISTINCT mp.participant_id)
        FILTER (WHERE mp.role IN ('provider', 'both'))
        AS provider_count,
    COUNT(DISTINCT mp.participant_id)
        FILTER (WHERE mp.role IN ('consumer', 'both'))
        AS consumer_count,
    COUNT(DISTINCT ml.listing_id)
        FILTER (WHERE ml.listing_status = 'published')
        AS published_listings
FROM api_products ap
LEFT JOIN marketplace_listings ml
    ON ml.product_id = ap.product_id
LEFT JOIN marketplace_participants mp
    ON mp.participant_id = ml.participant_id
GROUP BY ap.product_id, ap.product_name
ORDER BY ap.product_name;

-- ============================================================
-- 26. PLATFORM PERFORMANCE REPORT
-- ============================================================

SELECT *
FROM platform_product_report;

SELECT *
FROM platform_revenue_report;

-- ============================================================
-- 27. API USAGE AGGREGATION
-- ============================================================

SELECT
    ap.platform_name,
    a.application_name,
    COUNT(au.usage_id) AS request_count,
    COALESCE(SUM(au.usage_units), 0) AS total_usage,
    COALESCE(SUM(au.estimated_charge), 0) AS total_charge
FROM platforms ap
JOIN api_products product
    ON product.platform_id = ap.platform_id
JOIN applications a
    ON a.product_id = product.product_id
LEFT JOIN subscriptions s
    ON s.application_id = a.application_id
LEFT JOIN api_usage au
    ON au.subscription_id = s.subscription_id
GROUP BY ap.platform_name, a.application_name
ORDER BY total_usage DESC;

-- ============================================================
-- 28. COMMON TABLE EXPRESSION: DEVELOPER ECOSYSTEM
-- ============================================================

WITH developer_activity AS (
    SELECT
        d.developer_id,
        d.full_name,
        d.developer_email,
        COUNT(DISTINCT a.application_id) AS application_count,
        COUNT(DISTINCT s.subscription_id) AS subscription_count,
        COALESCE(SUM(s.usage_count), 0) AS total_usage
    FROM developers d
    LEFT JOIN applications a
        ON a.developer_id = d.developer_id
    LEFT JOIN subscriptions s
        ON s.application_id = a.application_id
    GROUP BY
        d.developer_id,
        d.full_name,
        d.developer_email
)
SELECT
    *,
    CASE
        WHEN total_usage > 10000 THEN 'HIGH_ACTIVITY'
        WHEN total_usage > 0 THEN 'ACTIVE'
        ELSE 'ONBOARDING'
    END AS ecosystem_segment
FROM developer_activity
ORDER BY total_usage DESC;

-- ============================================================
-- 29. FAILURE AND POLICY CONFLICT REPORT
-- ============================================================

SELECT
    a.application_name,
    a.status,
    d.status AS developer_status,
    COUNT(r.scope_id) FILTER (
        WHERE r.approved = FALSE
    ) AS unapproved_scopes
FROM applications a
JOIN developers d
    ON d.developer_id = a.developer_id
LEFT JOIN application_scope_requests r
    ON r.application_id = a.application_id
GROUP BY
    a.application_id,
    a.application_name,
    a.status,
    d.status;

-- ============================================================
-- 30. REPORTING: NETWORK GROWTH
-- ============================================================

SELECT
    p.platform_name,
    COUNT(*) FILTER (
        WHERE mp.role IN ('provider', 'both')
    ) AS provider_population,
    COUNT(*) FILTER (
        WHERE mp.role IN ('consumer', 'both')
    ) AS consumer_population,
    AVG(mp.quality_score) AS average_quality,
    COUNT(*) AS total_participant_records
FROM platforms p
LEFT JOIN marketplace_participants mp
    ON mp.platform_id = p.platform_id
   AND mp.active = TRUE
GROUP BY p.platform_id, p.platform_name;

-- ============================================================
-- 31. REPORTING: API PRODUCT PERFORMANCE
-- ============================================================

SELECT
    ap.product_name,
    av.version_number,
    COUNT(DISTINCT ae.endpoint_id) AS endpoint_count,
    COUNT(DISTINCT a.application_id) AS integrated_applications,
    COUNT(DISTINCT s.subscription_id) AS subscriptions
FROM api_products ap
JOIN api_versions av
    ON av.product_id = ap.product_id
LEFT JOIN api_endpoints ae
    ON ae.version_id = av.version_id
LEFT JOIN applications a
    ON a.product_id = ap.product_id
LEFT JOIN subscriptions s
    ON s.application_id = a.application_id
GROUP BY
    ap.product_id,
    ap.product_name,
    av.version_id,
    av.version_number
ORDER BY ap.product_name, av.version_number;

-- ============================================================
-- 32. SECURITY: CREDENTIAL REVOCATION
-- ============================================================

UPDATE api_credentials
SET revoked_at = NOW()
WHERE credential_id = -1;

-- ============================================================
-- 33. OPERATIONAL POLICY: PLATFORM MAINTENANCE
-- ============================================================

-- Example of an explicit maintenance transition.
-- The platform can later be restored to active status.

UPDATE platforms
SET status = 'maintenance'
WHERE platform_name = 'Enterprise API Marketplace'
  AND status = 'active';

UPDATE platforms
SET status = 'active'
WHERE platform_name = 'Enterprise API Marketplace'
  AND status = 'maintenance';

-- ============================================================
-- 34. FINAL AUDIT REPORT
-- ============================================================

SELECT
    event_type,
    entity_type,
    entity_id,
    actor,
    event_details,
    occurred_at
FROM audit_events
ORDER BY occurred_at DESC;

-- ============================================================
-- 35. SECURITY AND OPERATIONAL NOTES
-- ============================================================

-- Production deployment should:
--
-- 1. Use a non-owner application database role.
-- 2. Restrict schema access and grant EXECUTE on approved functions.
-- 3. Never store plaintext API credentials.
-- 4. Store keyed hashes of high-entropy API tokens.
-- 5. Use TLS and authenticated connections.
-- 6. Implement distributed rate limiting at the API gateway.
-- 7. Rotate credentials and enforce expiry.
-- 8. Use idempotency keys for retry-safe operations.
-- 9. Partition large api_usage tables by occurred_at.
-- 10. Archive audit events under a retention policy.
-- 11. Reconcile quota counters against the usage ledger.
-- 12. Use serializable transactions or carefully ordered row locks
--     for workflows involving multiple global resources.
-- 13. Use database roles and row-level security for tenant isolation.
-- 14. Restrict direct table updates to authorized service roles.
--
-- The usage function provides transactional quota accounting.
-- Network-effect scores are analytical indicators, not causal
-- estimates of actual economic value.
-- ============================================================
