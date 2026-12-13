/*
===============================================================================
ENTERPRISE PRODUCT MANAGEMENT AND GOVERNANCE SYSTEM
Database: PostgreSQL 15+
Features:
  1. Enterprise requirements management
  2. Role-based access control
  3. Security classifications
  4. Compliance framework mapping
  5. Enterprise integrations
  6. Audit history
  7. Controlled requirement lifecycle
===============================================================================
*/

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE SCHEMA IF NOT EXISTS enterprise_pm;

SET search_path TO enterprise_pm, public;

-- ---------------------------------------------------------------------------
-- ENUMERATIONS
-- ---------------------------------------------------------------------------

CREATE TYPE user_role AS ENUM (
    'ADMIN',
    'PRODUCT_MANAGER',
    'SECURITY_OFFICER',
    'COMPLIANCE_OFFICER',
    'DEVELOPER',
    'VIEWER'
);

CREATE TYPE security_classification AS ENUM (
    'PUBLIC',
    'INTERNAL',
    'CONFIDENTIAL',
    'RESTRICTED'
);

CREATE TYPE requirement_status AS ENUM (
    'DRAFT',
    'UNDER_REVIEW',
    'APPROVED',
    'IMPLEMENTED',
    'REJECTED'
);

-- ---------------------------------------------------------------------------
-- USERS
-- ---------------------------------------------------------------------------

CREATE TABLE users (
    user_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    full_name VARCHAR(100) NOT NULL,
    role user_role NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT users_name_not_empty
        CHECK (length(trim(full_name)) > 0)
);

-- ---------------------------------------------------------------------------
-- REQUIREMENTS
-- ---------------------------------------------------------------------------

CREATE TABLE requirements (
    requirement_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    title VARCHAR(200) NOT NULL,
    description VARCHAR(5000) NOT NULL,

    owner_id UUID NOT NULL REFERENCES users(user_id),

    classification security_classification NOT NULL
        DEFAULT 'INTERNAL',

    status requirement_status NOT NULL DEFAULT 'DRAFT',

    priority SMALLINT NOT NULL
        CHECK (priority BETWEEN 1 AND 5),

    version INTEGER NOT NULL DEFAULT 1
        CHECK (version > 0),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT requirements_title_not_empty
        CHECK (length(trim(title)) > 0),

    CONSTRAINT requirements_description_not_empty
        CHECK (length(trim(description)) > 0)
);

CREATE INDEX idx_requirements_owner
    ON requirements(owner_id);

CREATE INDEX idx_requirements_status
    ON requirements(status);

CREATE INDEX idx_requirements_priority
    ON requirements(priority DESC);

CREATE INDEX idx_requirements_classification
    ON requirements(classification);

CREATE INDEX idx_requirements_created
    ON requirements(created_at DESC);

-- ---------------------------------------------------------------------------
-- COMPLIANCE FRAMEWORKS
-- ---------------------------------------------------------------------------

CREATE TABLE compliance_frameworks (
    framework_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    framework_code VARCHAR(30) NOT NULL UNIQUE,
    framework_name VARCHAR(150) NOT NULL,
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT framework_code_not_empty
        CHECK (length(trim(framework_code)) > 0)
);

INSERT INTO compliance_frameworks
    (framework_code, framework_name, description)
VALUES
    ('ISO27001', 'ISO/IEC 27001',
     'Information security management system requirements.'),
    ('SOC2', 'SOC 2',
     'Service organization security and trust criteria.'),
    ('GDPR', 'General Data Protection Regulation',
     'European personal data protection requirements.'),
    ('NIST', 'NIST Cybersecurity Framework',
     'Cybersecurity risk management framework.'),
    ('HIPAA', 'Health Insurance Portability and Accountability Act',
     'US healthcare information protection requirements.'),
    ('PCI_DSS', 'Payment Card Industry Data Security Standard',
     'Payment card data security requirements.')
ON CONFLICT (framework_code) DO NOTHING;

CREATE TABLE requirement_compliance (
    requirement_id UUID NOT NULL
        REFERENCES requirements(requirement_id) ON DELETE CASCADE,

    framework_id SMALLINT NOT NULL
        REFERENCES compliance_frameworks(framework_id),

    mapped_by UUID NOT NULL REFERENCES users(user_id),
    mapped_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (requirement_id, framework_id)
);

CREATE INDEX idx_requirement_compliance_framework
    ON requirement_compliance(framework_id);

-- ---------------------------------------------------------------------------
-- ENTERPRISE INTEGRATIONS
-- ---------------------------------------------------------------------------

CREATE TABLE integrations (
    integration_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    integration_name VARCHAR(100) NOT NULL UNIQUE,
    endpoint TEXT NOT NULL,

    owner_id UUID NOT NULL REFERENCES users(user_id),

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT integration_name_not_empty
        CHECK (length(trim(integration_name)) > 0),

    CONSTRAINT integration_https_only
        CHECK (
            endpoint ~ '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^[:space:]]*)?$'
        ),

    CONSTRAINT integration_endpoint_length
        CHECK (length(endpoint) <= 2048)
);

-- ---------------------------------------------------------------------------
-- AUDIT HISTORY
-- ---------------------------------------------------------------------------

CREATE TABLE audit_log (
    event_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    actor_id UUID REFERENCES users(user_id),

    action VARCHAR(100) NOT NULL,

    resource_type VARCHAR(50) NOT NULL,
    resource_id UUID,

    event_details JSONB NOT NULL DEFAULT '{}'::JSONB,

    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT audit_action_not_empty
        CHECK (length(trim(action)) > 0)
);

CREATE INDEX idx_audit_actor
    ON audit_log(actor_id);

CREATE INDEX idx_audit_resource
    ON audit_log(resource_type, resource_id);

CREATE INDEX idx_audit_occurred
    ON audit_log(occurred_at DESC);

CREATE INDEX idx_audit_details
    ON audit_log USING GIN(event_details);

-- ---------------------------------------------------------------------------
-- ROLE PERMISSIONS
-- ---------------------------------------------------------------------------

CREATE TABLE role_permissions (
    role user_role NOT NULL,
    permission VARCHAR(100) NOT NULL,

    PRIMARY KEY (role, permission)
);

INSERT INTO role_permissions(role, permission)
VALUES
    ('ADMIN', '*'),

    ('PRODUCT_MANAGER', 'requirement.create'),
    ('PRODUCT_MANAGER', 'requirement.update'),
    ('PRODUCT_MANAGER', 'requirement.submit'),
    ('PRODUCT_MANAGER', 'requirement.approve'),
    ('PRODUCT_MANAGER', 'requirement.read'),
    ('PRODUCT_MANAGER', 'integration.create'),

    ('SECURITY_OFFICER', 'requirement.read'),
    ('SECURITY_OFFICER', 'requirement.security'),
    ('SECURITY_OFFICER', 'integration.create'),

    ('COMPLIANCE_OFFICER', 'requirement.read'),
    ('COMPLIANCE_OFFICER', 'requirement.compliance'),
    ('COMPLIANCE_OFFICER', 'requirement.approve'),

    ('DEVELOPER', 'requirement.read'),
    ('DEVELOPER', 'requirement.implement'),

    ('VIEWER', 'requirement.read');

-- ---------------------------------------------------------------------------
-- SECURITY CLEARANCE FUNCTION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION has_security_clearance(
    p_role user_role,
    p_classification security_classification
)
RETURNS BOOLEAN
LANGUAGE SQL
IMMUTABLE
STRICT
AS $$
    SELECT
        CASE p_role
            WHEN 'ADMIN' THEN 4
            WHEN 'SECURITY_OFFICER' THEN 4
            WHEN 'PRODUCT_MANAGER' THEN 3
            WHEN 'COMPLIANCE_OFFICER' THEN 3
            WHEN 'DEVELOPER' THEN 2
            WHEN 'VIEWER' THEN 1
        END
        >=
        CASE p_classification
            WHEN 'PUBLIC' THEN 1
            WHEN 'INTERNAL' THEN 2
            WHEN 'CONFIDENTIAL' THEN 3
            WHEN 'RESTRICTED' THEN 4
        END;
$$;

-- ---------------------------------------------------------------------------
-- PERMISSION CHECK FUNCTION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION check_permission(
    p_user_id UUID,
    p_permission VARCHAR
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM users u
        JOIN role_permissions rp
          ON rp.role = u.role
        WHERE u.user_id = p_user_id
          AND u.is_active = TRUE
          AND (
              rp.permission = '*'
              OR rp.permission = p_permission
          )
    );
$$;

-- ---------------------------------------------------------------------------
-- AUDIT FUNCTION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION record_audit(
    p_actor_id UUID,
    p_action VARCHAR,
    p_resource_type VARCHAR,
    p_resource_id UUID,
    p_details JSONB DEFAULT '{}'::JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_event_id UUID;
BEGIN
    INSERT INTO audit_log (
        actor_id,
        action,
        resource_type,
        resource_id,
        event_details
    )
    VALUES (
        p_actor_id,
        p_action,
        p_resource_type,
        p_resource_id,
        COALESCE(p_details, '{}'::JSONB)
    )
    RETURNING event_id INTO v_event_id;

    RETURN v_event_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- REQUIREMENT CREATION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION create_requirement(
    p_actor_id UUID,
    p_title VARCHAR,
    p_description VARCHAR,
    p_priority SMALLINT,
    p_classification security_classification,
    p_frameworks VARCHAR[] DEFAULT ARRAY[]::VARCHAR[]
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_requirement_id UUID;
    v_framework VARCHAR;
    v_framework_id SMALLINT;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.create') THEN
        RAISE EXCEPTION 'Permission denied: requirement.create';
    END IF;

    IF p_title IS NULL OR length(trim(p_title)) = 0
       OR length(p_title) > 200 THEN
        RAISE EXCEPTION 'Invalid requirement title';
    END IF;

    IF p_description IS NULL
       OR length(trim(p_description)) = 0
       OR length(p_description) > 5000 THEN
        RAISE EXCEPTION 'Invalid requirement description';
    END IF;

    IF p_priority IS NULL OR p_priority NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Priority must be between 1 and 5';
    END IF;

    IF p_frameworks IS NULL OR cardinality(p_frameworks) > 20 THEN
        RAISE EXCEPTION 'Invalid compliance framework list';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM unnest(p_frameworks) AS f(code)
        GROUP BY code
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'Duplicate compliance frameworks';
    END IF;

    INSERT INTO requirements (
        title,
        description,
        owner_id,
        priority,
        classification
    )
    VALUES (
        trim(p_title),
        trim(p_description),
        p_actor_id,
        p_priority,
        p_classification
    )
    RETURNING requirement_id INTO v_requirement_id;

    FOREACH v_framework IN ARRAY p_frameworks LOOP
        SELECT framework_id
        INTO v_framework_id
        FROM compliance_frameworks
        WHERE framework_code = v_framework
          AND is_active = TRUE;

        IF v_framework_id IS NULL THEN
            RAISE EXCEPTION 'Unsupported compliance framework: %',
                v_framework;
        END IF;

        INSERT INTO requirement_compliance (
            requirement_id,
            framework_id,
            mapped_by
        )
        VALUES (
            v_requirement_id,
            v_framework_id,
            p_actor_id
        );
    END LOOP;

    PERFORM record_audit(
        p_actor_id,
        'REQUIREMENT_CREATED',
        'REQUIREMENT',
        v_requirement_id
    );

    RETURN v_requirement_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- REQUIREMENT UPDATE
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION update_requirement(
    p_actor_id UUID,
    p_requirement_id UUID,
    p_title VARCHAR,
    p_description VARCHAR,
    p_priority SMALLINT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_owner UUID;
    v_status requirement_status;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.update') THEN
        RAISE EXCEPTION 'Permission denied: requirement.update';
    END IF;

    SELECT owner_id, status
    INTO v_owner, v_status
    FROM requirements
    WHERE requirement_id = p_requirement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Requirement not found';
    END IF;

    IF v_owner <> p_actor_id
       AND NOT check_permission(p_actor_id, 'admin.internal') THEN
        RAISE EXCEPTION 'Only owner or administrator can update';
    END IF;

    IF v_status NOT IN ('DRAFT', 'REJECTED') THEN
        RAISE EXCEPTION 'Requirement is not editable';
    END IF;

    IF p_title IS NULL OR length(trim(p_title)) = 0
       OR length(p_title) > 200 THEN
        RAISE EXCEPTION 'Invalid title';
    END IF;

    IF p_description IS NULL OR length(trim(p_description)) = 0
       OR length(p_description) > 5000 THEN
        RAISE EXCEPTION 'Invalid description';
    END IF;

    IF p_priority NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Invalid priority';
    END IF;

    UPDATE requirements
    SET title = trim(p_title),
        description = trim(p_description),
        priority = p_priority,
        version = version + 1,
        updated_at = NOW()
    WHERE requirement_id = p_requirement_id;

    PERFORM record_audit(
        p_actor_id,
        'REQUIREMENT_UPDATED',
        'REQUIREMENT',
        p_requirement_id
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- REQUIREMENT SUBMISSION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION submit_requirement(
    p_actor_id UUID,
    p_requirement_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_owner UUID;
    v_status requirement_status;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.submit') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    SELECT owner_id, status
    INTO v_owner, v_status
    FROM requirements
    WHERE requirement_id = p_requirement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Requirement not found';
    END IF;

    IF v_owner <> p_actor_id THEN
        RAISE EXCEPTION 'Only owner can submit';
    END IF;

    IF v_status NOT IN ('DRAFT', 'REJECTED') THEN
        RAISE EXCEPTION 'Invalid submission state';
    END IF;

    UPDATE requirements
    SET status = 'UNDER_REVIEW',
        version = version + 1,
        updated_at = NOW()
    WHERE requirement_id = p_requirement_id;

    PERFORM record_audit(
        p_actor_id,
        'REQUIREMENT_SUBMITTED',
        'REQUIREMENT',
        p_requirement_id
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- APPROVAL WORKFLOW
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION approve_requirement(
    p_actor_id UUID,
    p_requirement_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_owner UUID;
    v_status requirement_status;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.approve') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    SELECT owner_id, status
    INTO v_owner, v_status
    FROM requirements
    WHERE requirement_id = p_requirement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Requirement not found';
    END IF;

    IF v_owner = p_actor_id
       AND NOT check_permission(p_actor_id, 'admin.internal') THEN
        RAISE EXCEPTION 'Owner cannot approve own requirement';
    END IF;

    IF v_status <> 'UNDER_REVIEW' THEN
        RAISE EXCEPTION 'Requirement must be under review';
    END IF;

    UPDATE requirements
    SET status = 'APPROVED',
        version = version + 1,
        updated_at = NOW()
    WHERE requirement_id = p_requirement_id;

    PERFORM record_audit(
        p_actor_id,
        'REQUIREMENT_APPROVED',
        'REQUIREMENT',
        p_requirement_id
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- IMPLEMENTATION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION implement_requirement(
    p_actor_id UUID,
    p_requirement_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_status requirement_status;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.implement') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    SELECT status
    INTO v_status
    FROM requirements
    WHERE requirement_id = p_requirement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Requirement not found';
    END IF;

    IF v_status <> 'APPROVED' THEN
        RAISE EXCEPTION 'Only approved requirements can be implemented';
    END IF;

    UPDATE requirements
    SET status = 'IMPLEMENTED',
        version = version + 1,
        updated_at = NOW()
    WHERE requirement_id = p_requirement_id;

    PERFORM record_audit(
        p_actor_id,
        'REQUIREMENT_IMPLEMENTED',
        'REQUIREMENT',
        p_requirement_id
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- SECURITY CLASSIFICATION MANAGEMENT
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION change_classification(
    p_actor_id UUID,
    p_requirement_id UUID,
    p_classification security_classification
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.security') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    UPDATE requirements
    SET classification = p_classification,
        version = version + 1,
        updated_at = NOW()
    WHERE requirement_id = p_requirement_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Requirement not found';
    END IF;

    PERFORM record_audit(
        p_actor_id,
        'CLASSIFICATION_CHANGED',
        'REQUIREMENT',
        p_requirement_id
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- COMPLIANCE MAPPING
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION map_compliance(
    p_actor_id UUID,
    p_requirement_id UUID,
    p_frameworks VARCHAR[]
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_framework VARCHAR;
    v_framework_id SMALLINT;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.compliance') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    IF p_frameworks IS NULL OR cardinality(p_frameworks) > 20 THEN
        RAISE EXCEPTION 'Invalid framework list';
    END IF;

    PERFORM 1
    FROM requirements
    WHERE requirement_id = p_requirement_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Requirement not found';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM unnest(p_frameworks) AS f(code)
        GROUP BY code
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'Duplicate frameworks';
    END IF;

    DELETE FROM requirement_compliance
    WHERE requirement_id = p_requirement_id;

    FOREACH v_framework IN ARRAY p_frameworks LOOP
        SELECT framework_id
        INTO v_framework_id
        FROM compliance_frameworks
        WHERE framework_code = v_framework
          AND is_active = TRUE;

        IF v_framework_id IS NULL THEN
            RAISE EXCEPTION 'Unsupported framework: %', v_framework;
        END IF;

        INSERT INTO requirement_compliance (
            requirement_id,
            framework_id,
            mapped_by
        )
        VALUES (
            p_requirement_id,
            v_framework_id,
            p_actor_id
        );
    END LOOP;

    UPDATE requirements
    SET version = version + 1,
        updated_at = NOW()
    WHERE requirement_id = p_requirement_id;

    PERFORM record_audit(
        p_actor_id,
        'COMPLIANCE_MAPPED',
        'REQUIREMENT',
        p_requirement_id
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- INTEGRATION REGISTRATION
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION register_integration(
    p_actor_id UUID,
    p_name VARCHAR,
    p_endpoint TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_id UUID;
BEGIN
    IF NOT check_permission(p_actor_id, 'integration.create') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    IF p_name IS NULL OR length(trim(p_name)) = 0
       OR length(p_name) > 100 THEN
        RAISE EXCEPTION 'Invalid integration name';
    END IF;

    IF p_endpoint IS NULL
       OR length(p_endpoint) > 2048
       OR p_endpoint !~ '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^[:space:]]*)?$'
       OR p_endpoint ~* '^https://localhost([:/]|$)' THEN
        RAISE EXCEPTION 'Invalid HTTPS endpoint';
    END IF;

    INSERT INTO integrations (
        integration_name,
        endpoint,
        owner_id
    )
    VALUES (
        trim(p_name),
        p_endpoint,
        p_actor_id
    )
    RETURNING integration_id INTO v_id;

    PERFORM record_audit(
        p_actor_id,
        'INTEGRATION_REGISTERED',
        'INTEGRATION',
        v_id
    );

    RETURN v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- SECURITY-AWARE REQUIREMENT VIEW
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION get_requirement(
    p_actor_id UUID,
    p_requirement_id UUID
)
RETURNS TABLE (
    requirement_id UUID,
    title VARCHAR,
    description VARCHAR,
    owner_id UUID,
    classification security_classification,
    status requirement_status,
    priority SMALLINT,
    version INTEGER,
    compliance_frameworks TEXT[]
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = enterprise_pm, pg_temp
AS $$
DECLARE
    v_role user_role;
    v_classification security_classification;
BEGIN
    IF NOT check_permission(p_actor_id, 'requirement.read') THEN
        RAISE EXCEPTION 'Permission denied';
    END IF;

    SELECT u.role, r.classification
    INTO v_role, v_classification
    FROM users u
    CROSS JOIN requirements r
    WHERE u.user_id = p_actor_id
      AND r.requirement_id = p_requirement_id
      AND u.is_active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'User or requirement not found';
    END IF;

    IF NOT has_security_clearance(v_role, v_classification) THEN
        RAISE EXCEPTION 'Insufficient security clearance';
    END IF;

    RETURN QUERY
    SELECT
        r.requirement_id,
        r.title,
        r.description,
        r.owner_id,
        r.classification,
        r.status,
        r.priority,
        r.version,
        COALESCE(
            array_agg(cf.framework_code ORDER BY cf.framework_code)
                FILTER (WHERE cf.framework_code IS NOT NULL),
            ARRAY[]::TEXT[]
        )
    FROM requirements r
    LEFT JOIN requirement_compliance rc
        ON rc.requirement_id = r.requirement_id
    LEFT JOIN compliance_frameworks cf
        ON cf.framework_id = rc.framework_id
    WHERE r.requirement_id = p_requirement_id
    GROUP BY r.requirement_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- AUDIT REPORT
-- ---------------------------------------------------------------------------

CREATE OR REPLACE VIEW enterprise_audit_summary AS
SELECT
    action,
    resource_type,
    COUNT(*) AS total_events,
    MIN(occurred_at) AS first_event,
    MAX(occurred_at) AS latest_event
FROM audit_log
GROUP BY action, resource_type;

-- ---------------------------------------------------------------------------
-- REQUIREMENT DASHBOARD
-- ---------------------------------------------------------------------------

CREATE OR REPLACE VIEW requirement_dashboard AS
SELECT
    status,
    classification,
    priority,
    COUNT(*) AS requirement_count
FROM requirements
GROUP BY status, classification, priority;

-- ---------------------------------------------------------------------------
-- DEMONSTRATION DATA
-- ---------------------------------------------------------------------------

INSERT INTO users (full_name, role)
VALUES
    ('Enterprise Administrator', 'ADMIN'),
    ('Product Manager', 'PRODUCT_MANAGER'),
    ('Security Officer', 'SECURITY_OFFICER'),
    ('Compliance Officer', 'COMPLIANCE_OFFICER'),
    ('Development Engineer', 'DEVELOPER');

-- Demonstration records use deterministic user lookup rather than
-- hardcoded user UUID values.

DO $$
DECLARE
    v_admin UUID;
    v_product UUID;
    v_security UUID;
    v_compliance UUID;
    v_developer UUID;
    v_requirement UUID;
    v_integration UUID;
BEGIN
    SELECT user_id INTO v_admin
    FROM enterprise_pm.users
    WHERE full_name = 'Enterprise Administrator';

    SELECT user_id INTO v_product
    FROM enterprise_pm.users
    WHERE full_name = 'Product Manager';

    SELECT user_id INTO v_security
    FROM enterprise_pm.users
    WHERE full_name = 'Security Officer';

    SELECT user_id INTO v_compliance
    FROM enterprise_pm.users
    WHERE full_name = 'Compliance Officer';

    SELECT user_id INTO v_developer
    FROM enterprise_pm.users
    WHERE full_name = 'Development Engineer';

    v_requirement := enterprise_pm.create_requirement(
        v_product,
        'Centralized Identity Management',
        'Implement enterprise SSO, MFA, identity auditing and access controls.',
        5,
        'CONFIDENTIAL',
        ARRAY['ISO27001', 'SOC2', 'GDPR']::VARCHAR[]
    );

    enterprise_pm.submit_requirement(v_product, v_requirement);

    enterprise_pm.approve_requirement(v_security, v_requirement);

    enterprise_pm.implement_requirement(v_developer, v_requirement);

    enterprise_pm.map_compliance(
        v_compliance,
        v_requirement,
        ARRAY['ISO27001', 'SOC2', 'GDPR', 'NIST']::VARCHAR[]
    );

    v_integration := enterprise_pm.register_integration(
        v_admin,
        'Enterprise Identity Provider',
        'https://identity.example.com/api/v1'
    );

    RAISE NOTICE 'Requirement ID: %', v_requirement;
    RAISE NOTICE 'Integration ID: %', v_integration;
END;
$$;

COMMIT;

-- ---------------------------------------------------------------------------
-- USEFUL QUERIES
-- ---------------------------------------------------------------------------

-- View requirement status distribution:
-- SELECT * FROM enterprise_pm.requirement_dashboard;

-- View audit activity:
-- SELECT * FROM enterprise_pm.enterprise_audit_summary;

-- View compliance frameworks:
-- SELECT * FROM enterprise_pm.compliance_frameworks;

-- View integrations:
-- SELECT * FROM enterprise_pm.integrations;

-- View recent audit events:
-- SELECT * FROM enterprise_pm.audit_log
-- ORDER BY occurred_at DESC
-- LIMIT 50;

-- IMPORTANT SECURITY DEPLOYMENT NOTES:
-- 1. Run the application through a dedicated PostgreSQL service role.
-- 2. Revoke direct writes to protected tables from application users.
-- 3. Grant EXECUTE on approved stored procedures only.
-- 4. Configure database authentication and TLS.
-- 5. Use Row-Level Security for multi-tenant deployments.
-- 6. Protect audit records with restricted database privileges.
-- 7. Keep integration credentials in an external secrets manager.
-- 8. Perform actual HTTPS destination and DNS/IP validation in the
--    integration execution service to prevent SSRF.
-- 9. The demonstration functions provide application-level RBAC;
--    they do not replace production identity authentication.
