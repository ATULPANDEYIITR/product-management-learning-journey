-- ============================================================
-- PRODUCT LAUNCH MANAGEMENT AND GOVERNANCE DATABASE
-- PostgreSQL 14+
--
-- Models:
-- Products, launch strategies, markets, stakeholders,
-- dependencies, milestones, risks, readiness gates,
-- approvals, launch execution and audit history.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS product_launch;

SET search_path TO product_launch, public;

-- ============================================================
-- ENUMERATED DOMAIN TYPES
-- ============================================================

CREATE TYPE launch_status AS ENUM (
    'PLANNING',
    'IN_PROGRESS',
    'READY',
    'APPROVED',
    'LAUNCHED',
    'PAUSED',
    'CANCELLED',
    'ROLLED_BACK'
);

CREATE TYPE task_status AS ENUM (
    'NOT_STARTED',
    'IN_PROGRESS',
    'COMPLETED',
    'BLOCKED'
);

CREATE TYPE risk_severity AS ENUM (
    'LOW',
    'MEDIUM',
    'HIGH',
    'CRITICAL'
);

CREATE TYPE gate_status AS ENUM (
    'PENDING',
    'PASSED',
    'FAILED'
);

CREATE TYPE approval_status AS ENUM (
    'PENDING',
    'APPROVED',
    'REJECTED',
    'REVOKED'
);

CREATE TYPE stakeholder_role AS ENUM (
    'PRODUCT_MANAGER',
    'ENGINEERING_LEAD',
    'SECURITY_LEAD',
    'MARKETING_LEAD',
    'SALES_LEAD',
    'OPERATIONS_LEAD',
    'LEGAL_REPRESENTATIVE',
    'EXECUTIVE_SPONSOR'
);

-- ============================================================
-- REPOSITORY OF PRODUCTS AND LAUNCHES
-- ============================================================

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_code VARCHAR(40) NOT NULL UNIQUE,
    product_name VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    product_category VARCHAR(100) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT product_name_nonempty
        CHECK (length(trim(product_name)) > 0)
);

CREATE TABLE launch_strategies (
    strategy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    strategy_name VARCHAR(150) NOT NULL,
    target_market VARCHAR(150) NOT NULL,
    target_segment VARCHAR(150) NOT NULL,
    positioning TEXT NOT NULL,
    pricing_model VARCHAR(100) NOT NULL,
    release_model VARCHAR(50) NOT NULL,
    rollout_percentage INTEGER NOT NULL DEFAULT 10,
    marketing_budget NUMERIC(14,2) NOT NULL DEFAULT 0,
    strategy_document TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT rollout_percentage_valid
        CHECK (rollout_percentage BETWEEN 1 AND 100),

    CONSTRAINT marketing_budget_nonnegative
        CHECK (marketing_budget >= 0),

    CONSTRAINT release_model_valid
        CHECK (release_model IN (
            'BIG_BANG',
            'PHASED',
            'PILOT',
            'BETA',
            'SOFT_LAUNCH'
        ))
);

CREATE TABLE launches (
    launch_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    strategy_id BIGINT NOT NULL REFERENCES launch_strategies(strategy_id),
    launch_name VARCHAR(200) NOT NULL,
    target_release_date DATE NOT NULL,
    actual_release_date DATE,
    status launch_status NOT NULL DEFAULT 'PLANNING',
    rollback_plan TEXT NOT NULL,
    release_notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT launch_name_nonempty
        CHECK (length(trim(launch_name)) > 0),

    CONSTRAINT release_date_consistency
        CHECK (
            actual_release_date IS NULL
            OR actual_release_date >= target_release_date
        )
);

-- ============================================================
-- STAKEHOLDER MANAGEMENT
-- ============================================================

CREATE TABLE stakeholders (
    stakeholder_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_code VARCHAR(50) NOT NULL UNIQUE,
    full_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    department VARCHAR(100) NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT stakeholder_name_nonempty
        CHECK (length(trim(full_name)) > 0)
);

CREATE TABLE launch_stakeholders (
    launch_id BIGINT NOT NULL REFERENCES launches(launch_id),
    stakeholder_id BIGINT NOT NULL REFERENCES stakeholders(stakeholder_id),
    role stakeholder_role NOT NULL,
    is_accountable BOOLEAN NOT NULL DEFAULT FALSE,
    can_approve BOOLEAN NOT NULL DEFAULT FALSE,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (launch_id, stakeholder_id, role)
);

CREATE INDEX idx_launch_stakeholders_role
    ON launch_stakeholders(launch_id, role);

CREATE INDEX idx_launch_stakeholders_approvers
    ON launch_stakeholders(launch_id, can_approve)
    WHERE can_approve = TRUE;

-- ============================================================
-- TASKS AND DEPENDENCIES
-- ============================================================

CREATE TABLE launch_tasks (
    task_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    launch_id BIGINT NOT NULL REFERENCES launches(launch_id),
    task_code VARCHAR(50) NOT NULL,
    task_name VARCHAR(200) NOT NULL,
    description TEXT,
    department VARCHAR(100) NOT NULL,
    owner_id BIGINT NOT NULL REFERENCES stakeholders(stakeholder_id),
    priority INTEGER NOT NULL DEFAULT 3,
    status task_status NOT NULL DEFAULT 'NOT_STARTED',
    completion_percentage INTEGER NOT NULL DEFAULT 0,
    start_date DATE,
    due_date DATE NOT NULL,
    completed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (launch_id, task_code),

    CONSTRAINT task_priority_valid
        CHECK (priority BETWEEN 1 AND 5),

    CONSTRAINT task_completion_valid
        CHECK (completion_percentage BETWEEN 0 AND 100),

    CONSTRAINT task_dates_valid
        CHECK (start_date IS NULL OR start_date <= due_date),

    CONSTRAINT task_completion_consistent
        CHECK (
            (status = 'COMPLETED' AND completion_percentage = 100
                AND completed_at IS NOT NULL)
            OR
            (status <> 'COMPLETED' AND completed_at IS NULL)
        )
);

CREATE TABLE task_dependencies (
    task_id BIGINT NOT NULL REFERENCES launch_tasks(task_id)
        ON DELETE CASCADE,
    depends_on_task_id BIGINT NOT NULL REFERENCES launch_tasks(task_id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (task_id, depends_on_task_id),

    CONSTRAINT no_self_dependency
        CHECK (task_id <> depends_on_task_id)
);

CREATE INDEX idx_tasks_launch_status
    ON launch_tasks(launch_id, status);

CREATE INDEX idx_tasks_owner_due
    ON launch_tasks(owner_id, due_date);

CREATE INDEX idx_task_dependencies_reverse
    ON task_dependencies(depends_on_task_id);

-- ============================================================
-- RISK MANAGEMENT
-- ============================================================

CREATE TABLE launch_risks (
    risk_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    launch_id BIGINT NOT NULL REFERENCES launches(launch_id),
    risk_code VARCHAR(50) NOT NULL,
    description TEXT NOT NULL,
    probability INTEGER NOT NULL,
    impact INTEGER NOT NULL,
    severity risk_severity GENERATED ALWAYS AS (
        CASE
            WHEN probability * impact >= 20 THEN 'CRITICAL'::risk_severity
            WHEN probability * impact >= 12 THEN 'HIGH'::risk_severity
            WHEN probability * impact >= 6 THEN 'MEDIUM'::risk_severity
            ELSE 'LOW'::risk_severity
        END
    ) STORED,
    mitigation TEXT NOT NULL,
    owner_id BIGINT NOT NULL REFERENCES stakeholders(stakeholder_id),
    resolved BOOLEAN NOT NULL DEFAULT FALSE,
    resolution TEXT,
    resolved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (launch_id, risk_code),

    CONSTRAINT risk_probability_valid
        CHECK (probability BETWEEN 1 AND 5),

    CONSTRAINT risk_impact_valid
        CHECK (impact BETWEEN 1 AND 5),

    CONSTRAINT risk_resolution_consistent
        CHECK (
            (resolved = TRUE AND resolution IS NOT NULL
                AND resolved_at IS NOT NULL)
            OR
            (resolved = FALSE AND resolved_at IS NULL)
        )
);

CREATE INDEX idx_risks_launch_severity
    ON launch_risks(launch_id, severity, resolved);

CREATE INDEX idx_risks_unresolved
    ON launch_risks(launch_id)
    WHERE resolved = FALSE;

-- ============================================================
-- READINESS GATES
-- ============================================================

CREATE TABLE readiness_gates (
    gate_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    launch_id BIGINT NOT NULL REFERENCES launches(launch_id),
    gate_code VARCHAR(50) NOT NULL,
    gate_name VARCHAR(150) NOT NULL,
    description TEXT NOT NULL,
    mandatory BOOLEAN NOT NULL DEFAULT TRUE,
    status gate_status NOT NULL DEFAULT 'PENDING',
    evaluator_id BIGINT REFERENCES stakeholders(stakeholder_id),
    evidence TEXT,
    evaluated_at TIMESTAMPTZ,

    UNIQUE (launch_id, gate_code),

    CONSTRAINT gate_evaluation_consistent
        CHECK (
            (status = 'PENDING' AND evaluated_at IS NULL)
            OR
            (status <> 'PENDING' AND evaluator_id IS NOT NULL
                AND evidence IS NOT NULL AND evaluated_at IS NOT NULL)
        )
);

CREATE INDEX idx_gates_launch_status
    ON readiness_gates(launch_id, status, mandatory);

-- ============================================================
-- APPROVAL WORKFLOW
-- ============================================================

CREATE TABLE launch_approvals (
    approval_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    launch_id BIGINT NOT NULL REFERENCES launches(launch_id),
    stakeholder_id BIGINT NOT NULL REFERENCES stakeholders(stakeholder_id),
    approval_status approval_status NOT NULL DEFAULT 'PENDING',
    decision_comment TEXT,
    decided_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (launch_id, stakeholder_id),

    CONSTRAINT approval_decision_consistent
        CHECK (
            (approval_status = 'PENDING' AND decided_at IS NULL)
            OR
            (approval_status <> 'PENDING' AND decided_at IS NOT NULL)
        )
);

CREATE INDEX idx_approvals_launch_status
    ON launch_approvals(launch_id, approval_status);

-- ============================================================
-- AUDIT HISTORY
-- ============================================================

CREATE TABLE launch_audit (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    launch_id BIGINT NOT NULL REFERENCES launches(launch_id),
    event_type VARCHAR(100) NOT NULL,
    event_details JSONB NOT NULL DEFAULT '{}'::JSONB,
    performed_by BIGINT REFERENCES stakeholders(stakeholder_id),
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_launch_audit_history
    ON launch_audit(launch_id, occurred_at DESC);

CREATE INDEX idx_launch_audit_event
    ON launch_audit(event_type, occurred_at DESC);

-- ============================================================
-- UPDATED TIMESTAMP TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION update_launch_timestamp()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_launch_updated
BEFORE UPDATE ON launches
FOR EACH ROW
EXECUTE FUNCTION update_launch_timestamp();

-- ============================================================
-- TASK COMPLETION VALIDATION
-- ============================================================

CREATE OR REPLACE FUNCTION validate_task_completion()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    incomplete_count INTEGER;
BEGIN
    IF NEW.status = 'COMPLETED' THEN

        SELECT COUNT(*)
        INTO incomplete_count
        FROM task_dependencies dependency
        JOIN launch_tasks prerequisite
            ON prerequisite.task_id = dependency.depends_on_task_id
        WHERE dependency.task_id = NEW.task_id
          AND prerequisite.status <> 'COMPLETED';

        IF incomplete_count > 0 THEN
            RAISE EXCEPTION
                'Task % cannot complete: % dependencies remain incomplete',
                NEW.task_code,
                incomplete_count;
        END IF;

        NEW.completion_percentage := 100;
        NEW.completed_at := COALESCE(
            NEW.completed_at,
            CURRENT_TIMESTAMP
        );
    ELSE
        NEW.completed_at := NULL;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_task_completion
BEFORE INSERT OR UPDATE ON launch_tasks
FOR EACH ROW
EXECUTE FUNCTION validate_task_completion();

-- ============================================================
-- PREVENT INVALID DEPENDENCY INSERTION
-- ============================================================

CREATE OR REPLACE FUNCTION validate_task_dependency()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    source_launch BIGINT;
    dependency_launch BIGINT;
    creates_cycle BOOLEAN;
BEGIN
    SELECT launch_id
    INTO source_launch
    FROM launch_tasks
    WHERE task_id = NEW.task_id;

    SELECT launch_id
    INTO dependency_launch
    FROM launch_tasks
    WHERE task_id = NEW.depends_on_task_id;

    IF source_launch IS DISTINCT FROM dependency_launch THEN
        RAISE EXCEPTION
            'Task dependencies must belong to the same launch';
    END IF;

    -- Recursive traversal detects whether the new edge creates a cycle.
    WITH RECURSIVE dependency_chain(task_id) AS (
        SELECT NEW.depends_on_task_id

        UNION

        SELECT dependency.depends_on_task_id
        FROM task_dependencies dependency
        JOIN dependency_chain chain
          ON dependency.task_id = chain.task_id
    )
    SELECT EXISTS (
        SELECT 1
        FROM dependency_chain
        WHERE task_id = NEW.task_id
    )
    INTO creates_cycle;

    IF creates_cycle THEN
        RAISE EXCEPTION
            'Circular dependency is not permitted';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_dependency
BEFORE INSERT ON task_dependencies
FOR EACH ROW
EXECUTE FUNCTION validate_task_dependency();

-- ============================================================
-- RISK RESOLUTION VALIDATION
-- ============================================================

CREATE OR REPLACE FUNCTION validate_risk_resolution()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.resolved = TRUE AND OLD.resolved = FALSE THEN
        IF NEW.resolution IS NULL OR length(trim(NEW.resolution)) = 0 THEN
            RAISE EXCEPTION 'Risk resolution evidence is required';
        END IF;

        NEW.resolved_at := CURRENT_TIMESTAMP;
    END IF;

    IF NEW.resolved = FALSE THEN
        NEW.resolution := NULL;
        NEW.resolved_at := NULL;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_risk_resolution
BEFORE UPDATE ON launch_risks
FOR EACH ROW
EXECUTE FUNCTION validate_risk_resolution();

-- ============================================================
-- AUTOMATIC AUDIT FOR LAUNCH STATE CHANGES
-- ============================================================

CREATE OR REPLACE FUNCTION audit_launch_state()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO launch_audit (
            launch_id,
            event_type,
            event_details
        )
        VALUES (
            NEW.launch_id,
            'STATE_CHANGED',
            jsonb_build_object(
                'previous_status', OLD.status,
                'new_status', NEW.status
            )
        );
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_audit_launch_state
AFTER UPDATE ON launches
FOR EACH ROW
EXECUTE FUNCTION audit_launch_state();

-- ============================================================
-- READINESS EVALUATION FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION evaluate_launch_readiness(
    p_launch_id BIGINT
)
RETURNS TABLE (
    total_tasks BIGINT,
    completed_tasks BIGINT,
    completion_percentage NUMERIC,
    incomplete_tasks BIGINT,
    unresolved_high_risks BIGINT,
    failed_mandatory_gates BIGINT,
    readiness_passed BOOLEAN
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM launches
        WHERE launch_id = p_launch_id
    ) THEN
        RAISE EXCEPTION 'Launch % does not exist', p_launch_id;
    END IF;

    RETURN QUERY
    SELECT
        task_metrics.total_tasks,
        task_metrics.completed_tasks,

        CASE
            WHEN task_metrics.total_tasks = 0 THEN 0::NUMERIC
            ELSE ROUND(
                task_metrics.completed_tasks::NUMERIC
                / task_metrics.total_tasks * 100,
                2
            )
        END,

        task_metrics.incomplete_tasks,
        risk_metrics.unresolved_high_risks,
        gate_metrics.failed_mandatory_gates,

        (
            task_metrics.incomplete_tasks = 0
            AND risk_metrics.unresolved_high_risks = 0
            AND gate_metrics.failed_mandatory_gates = 0
        )

    FROM (
        SELECT
            COUNT(*) AS total_tasks,
            COUNT(*) FILTER (
                WHERE status = 'COMPLETED'
            ) AS completed_tasks,
            COUNT(*) FILTER (
                WHERE status <> 'COMPLETED'
            ) AS incomplete_tasks
        FROM launch_tasks
        WHERE launch_id = p_launch_id
    ) task_metrics

    CROSS JOIN (
        SELECT COUNT(*) AS unresolved_high_risks
        FROM launch_risks
        WHERE launch_id = p_launch_id
          AND resolved = FALSE
          AND severity IN ('HIGH', 'CRITICAL')
    ) risk_metrics

    CROSS JOIN (
        SELECT COUNT(*) AS failed_mandatory_gates
        FROM readiness_gates
        WHERE launch_id = p_launch_id
          AND mandatory = TRUE
          AND status <> 'PASSED'
    ) gate_metrics;
END;
$$;

-- ============================================================
-- LAUNCH APPROVAL PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE approve_launch(
    p_launch_id BIGINT,
    p_approver_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    current_status launch_status;
    authorized BOOLEAN;
    readiness_passed BOOLEAN;
BEGIN
    SELECT status
    INTO current_status
    FROM launches
    WHERE launch_id = p_launch_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Launch does not exist';
    END IF;

    IF current_status NOT IN (
        'PLANNING',
        'IN_PROGRESS',
        'READY'
    ) THEN
        RAISE EXCEPTION
            'Launch cannot be approved from state %',
            current_status;
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM launch_stakeholders assignment
        JOIN stakeholders stakeholder
          ON stakeholder.stakeholder_id = assignment.stakeholder_id
        WHERE assignment.launch_id = p_launch_id
          AND assignment.stakeholder_id = p_approver_id
          AND assignment.can_approve = TRUE
          AND stakeholder.active = TRUE
    )
    INTO authorized;

    IF NOT authorized THEN
        RAISE EXCEPTION 'Approver is not authorized';
    END IF;

    SELECT readiness_passed
    INTO readiness_passed
    FROM evaluate_launch_readiness(p_launch_id);

    IF NOT readiness_passed THEN
        RAISE EXCEPTION 'Launch readiness requirements not satisfied';
    END IF;

    UPDATE launches
    SET status = 'APPROVED'
    WHERE launch_id = p_launch_id;

    INSERT INTO launch_audit (
        launch_id,
        event_type,
        event_details,
        performed_by
    )
    VALUES (
        p_launch_id,
        'LAUNCH_APPROVED',
        jsonb_build_object(
            'approver_id', p_approver_id
        ),
        p_approver_id
    );
END;
$$;

-- ============================================================
-- RELEASE EXECUTION PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE execute_launch(
    p_launch_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    current_status launch_status;
    scheduled_date DATE;
    readiness_passed BOOLEAN;
BEGIN
    SELECT status, target_release_date
    INTO current_status, scheduled_date
    FROM launches
    WHERE launch_id = p_launch_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Launch does not exist';
    END IF;

    IF current_status <> 'APPROVED' THEN
        RAISE EXCEPTION 'Launch must be approved first';
    END IF;

    IF scheduled_date > CURRENT_DATE THEN
        RAISE EXCEPTION 'Scheduled release date has not arrived';
    END IF;

    SELECT readiness_passed
    INTO readiness_passed
    FROM evaluate_launch_readiness(p_launch_id);

    IF NOT readiness_passed THEN
        RAISE EXCEPTION 'Readiness conditions are no longer satisfied';
    END IF;

    UPDATE launches
    SET status = 'LAUNCHED',
        actual_release_date = CURRENT_DATE
    WHERE launch_id = p_launch_id;

    INSERT INTO launch_audit (
        launch_id,
        event_type,
        event_details
    )
    VALUES (
        p_launch_id,
        'PRODUCT_LAUNCHED',
        jsonb_build_object(
            'actual_release_date', CURRENT_DATE
        )
    );
END;
$$;

-- ============================================================
-- REPORTING VIEWS
-- ============================================================

CREATE OR REPLACE VIEW launch_overview AS
SELECT
    launch.launch_id,
    product.product_code,
    product.product_name,
    launch.launch_name,
    launch.target_release_date,
    launch.actual_release_date,
    launch.status,

    COUNT(DISTINCT task.task_id) AS total_tasks,

    COUNT(DISTINCT task.task_id)
        FILTER (WHERE task.status = 'COMPLETED')
        AS completed_tasks,

    COUNT(DISTINCT risk.risk_id)
        FILTER (
            WHERE risk.resolved = FALSE
              AND risk.severity IN ('HIGH', 'CRITICAL')
        ) AS unresolved_high_risks

FROM launches launch

JOIN products product
    ON product.product_id = launch.product_id

LEFT JOIN launch_tasks task
    ON task.launch_id = launch.launch_id

LEFT JOIN launch_risks risk
    ON risk.launch_id = launch.launch_id

GROUP BY
    launch.launch_id,
    product.product_code,
    product.product_name,
    launch.launch_name,
    launch.target_release_date,
    launch.actual_release_date,
    launch.status;

CREATE OR REPLACE VIEW stakeholder_workload AS
SELECT
    stakeholder.stakeholder_id,
    stakeholder.full_name,
    stakeholder.department,
    COUNT(task.task_id) AS assigned_tasks,
    COUNT(task.task_id)
        FILTER (WHERE task.status = 'COMPLETED')
        AS completed_tasks,
    COUNT(task.task_id)
        FILTER (
            WHERE task.status <> 'COMPLETED'
              AND task.due_date < CURRENT_DATE
        ) AS overdue_tasks

FROM stakeholders stakeholder

LEFT JOIN launch_tasks task
    ON task.owner_id = stakeholder.stakeholder_id

GROUP BY
    stakeholder.stakeholder_id,
    stakeholder.full_name,
    stakeholder.department;

-- ============================================================
-- SAMPLE DATA
-- ============================================================

INSERT INTO products (
    product_code,
    product_name,
    description,
    product_category
)
VALUES (
    'MP-001',
    'MarketPrism Analytics',
    'Enterprise business analytics and market intelligence platform.',
    'Enterprise Software'
);

INSERT INTO launch_strategies (
    product_id,
    strategy_name,
    target_market,
    target_segment,
    positioning,
    pricing_model,
    release_model,
    rollout_percentage,
    marketing_budget
)
VALUES (
    1,
    'India Enterprise Phased Launch',
    'India',
    'Mid-sized and large enterprises',
    'Secure and integrated analytics platform.',
    'Annual Subscription',
    'PHASED',
    25,
    500000.00
);

INSERT INTO launches (
    product_id,
    strategy_id,
    launch_name,
    target_release_date,
    rollback_plan,
    release_notes
)
VALUES (
    1,
    1,
    'MarketPrism India Release',
    CURRENT_DATE,
    'Disable new release, restore previous stable version and notify customers.',
    'Initial enterprise production release.'
);

INSERT INTO stakeholders (
    employee_code,
    full_name,
    email,
    department
)
VALUES
    ('EMP001', 'Product Director', 'director@example.com', 'Product'),
    ('EMP002', 'Engineering Lead', 'engineering@example.com', 'Engineering'),
    ('EMP003', 'Security Lead', 'security@example.com', 'Security'),
    ('EMP004', 'Marketing Lead', 'marketing@example.com', 'Marketing'),
    ('EMP005', 'Operations Lead', 'operations@example.com', 'Operations'),
    ('EMP006', 'Sales Lead', 'sales@example.com', 'Sales');

INSERT INTO launch_stakeholders (
    launch_id,
    stakeholder_id,
    role,
    is_accountable,
    can_approve
)
VALUES
    (1, 1, 'PRODUCT_MANAGER', TRUE, TRUE),
    (1, 2, 'ENGINEERING_LEAD', TRUE, FALSE),
    (1, 3, 'SECURITY_LEAD', TRUE, FALSE),
    (1, 4, 'MARKETING_LEAD', TRUE, FALSE),
    (1, 5, 'OPERATIONS_LEAD', TRUE, FALSE),
    (1, 6, 'SALES_LEAD', FALSE, FALSE);

-- Task ownership is linked to actual registered stakeholders.

INSERT INTO launch_tasks (
    launch_id,
    task_code,
    task_name,
    department,
    owner_id,
    priority,
    status,
    completion_percentage,
    due_date
)
VALUES
    (1, 'T1', 'Approve product requirements',
        'Product', 1, 1, 'COMPLETED', 100, CURRENT_DATE),
    (1, 'T2', 'Deploy production infrastructure',
        'Engineering', 2, 1, 'COMPLETED', 100, CURRENT_DATE),
    (1, 'T3', 'Complete security assessment',
        'Security', 3, 1, 'COMPLETED', 100, CURRENT_DATE),
    (1, 'T4', 'Prepare marketing campaign',
        'Marketing', 4, 2, 'COMPLETED', 100, CURRENT_DATE),
    (1, 'T5', 'Validate operational readiness',
        'Operations', 5, 1, 'COMPLETED', 100, CURRENT_DATE),
    (1, 'T6', 'Conduct customer onboarding rehearsal',
        'Sales', 6, 2, 'NOT_STARTED', 0, CURRENT_DATE);

INSERT INTO task_dependencies (
    task_id,
    depends_on_task_id
)
VALUES
    (2, 1),
    (3, 2),
    (4, 1),
    (5, 3),
    (5, 4),
    (6, 5);

INSERT INTO launch_risks (
    launch_id,
    risk_code,
    description,
    probability,
    impact,
    mitigation,
    owner_id,
    resolved,
    resolution
)
VALUES
    (
        1,
        'R1',
        'Unexpected production traffic',
        3,
        4,
        'Load testing and autoscaling.',
        2,
        TRUE,
        'Load tests passed and scaling configuration verified.'
    ),
    (
        1,
        'R2',
        'Unauthorized customer data access',
        2,
        5,
        'Encryption, access reviews and security testing.',
        3,
        TRUE,
        'Security assessment completed successfully.'
    ),
    (
        1,
        'R3',
        'Customer onboarding delays',
        3,
        3,
        'Training sessions and documented onboarding process.',
        6,
        FALSE,
        NULL
    ),
    (
        1,
        'R4',
        'Critical integration failure',
        4,
        5,
        'Integration testing and recovery procedures.',
        2,
        FALSE,
        NULL
    );

INSERT INTO readiness_gates (
    launch_id,
    gate_code,
    gate_name,
    description,
    mandatory
)
VALUES
    (1, 'G1', 'Product Readiness',
        'Product scope, requirements and acceptance criteria verified.', TRUE),
    (1, 'G2', 'Technical Readiness',
        'Production deployment and integration validated.', TRUE),
    (1, 'G3', 'Security Readiness',
        'Security testing and access controls verified.', TRUE),
    (1, 'G4', 'Marketing Readiness',
        'Marketing assets and campaign approvals completed.', TRUE),
    (1, 'G5', 'Operations Readiness',
        'Monitoring, support and incident response prepared.', TRUE),
    (1, 'G6', 'Optional Analytics Review',
        'Optional dashboard review.', FALSE);

-- Evidence is required before a gate can pass or fail.

UPDATE readiness_gates
SET status = 'PASSED',
    evaluator_id = 1,
    evidence = 'Product scope and acceptance criteria approved.',
    evaluated_at = CURRENT_TIMESTAMP
WHERE launch_id = 1
  AND gate_code = 'G1';

UPDATE readiness_gates
SET status = 'PASSED',
    evaluator_id = 2,
    evidence = 'Deployment and integration testing completed.',
    evaluated_at = CURRENT_TIMESTAMP
WHERE launch_id = 1
  AND gate_code = 'G2';

UPDATE readiness_gates
SET status = 'PASSED',
    evaluator_id = 3,
    evidence = 'Security assessment passed.',
    evaluated_at = CURRENT_TIMESTAMP
WHERE launch_id = 1
  AND gate_code = 'G3';

UPDATE readiness_gates
SET status = 'PASSED',
    evaluator_id = 4,
    evidence = 'Campaign materials approved.',
    evaluated_at = CURRENT_TIMESTAMP
WHERE launch_id = 1
  AND gate_code = 'G4';

UPDATE readiness_gates
SET status = 'PASSED',
    evaluator_id = 5,
    evidence = 'Monitoring and support procedures validated.',
    evaluated_at = CURRENT_TIMESTAMP
WHERE launch_id = 1
  AND gate_code = 'G5';

INSERT INTO launch_approvals (
    launch_id,
    stakeholder_id,
    approval_status,
    decision_comment,
    decided_at
)
VALUES
    (
        1,
        1,
        'PENDING',
        NULL,
        NULL
    );

COMMIT;

-- ============================================================
-- OPERATIONAL QUERIES
-- ============================================================

-- 1. Retrieve launch overview.

SELECT *
FROM launch_overview
ORDER BY target_release_date;

-- 2. Calculate task completion percentage.

SELECT
    launch_id,
    COUNT(*) AS total_tasks,
    COUNT(*) FILTER (
        WHERE status = 'COMPLETED'
    ) AS completed_tasks,
    ROUND(
        COUNT(*) FILTER (WHERE status = 'COMPLETED')::NUMERIC
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS completion_percentage
FROM launch_tasks
GROUP BY launch_id;

-- 3. Retrieve dependency execution order using recursive CTE.
-- The depth represents the number of dependency levels.

WITH RECURSIVE task_levels AS (
    SELECT
        task_id,
        0 AS depth
    FROM launch_tasks
    WHERE launch_id = 1
      AND NOT EXISTS (
          SELECT 1
          FROM task_dependencies dependency
          WHERE dependency.task_id = launch_tasks.task_id
      )

    UNION ALL

    SELECT
        dependency.task_id,
        parent.depth + 1
    FROM task_dependencies dependency
    JOIN task_levels parent
      ON dependency.depends_on_task_id = parent.task_id
)
SELECT
    task.task_code,
    task.task_name,
    MAX(levels.depth) AS dependency_depth
FROM task_levels levels
JOIN launch_tasks task
    ON task.task_id = levels.task_id
GROUP BY task.task_id, task.task_code, task.task_name
ORDER BY dependency_depth, task.task_code;

-- 4. Identify blocked tasks.

SELECT
    task.task_code,
    task.task_name,
    prerequisite.task_code AS incomplete_dependency
FROM launch_tasks task
JOIN task_dependencies dependency
    ON dependency.task_id = task.task_id
JOIN launch_tasks prerequisite
    ON prerequisite.task_id = dependency.depends_on_task_id
WHERE task.launch_id = 1
  AND prerequisite.status <> 'COMPLETED';

-- 5. Risk aggregation.

SELECT
    severity,
    COUNT(*) AS risk_count,
    COUNT(*) FILTER (WHERE resolved = TRUE) AS resolved_count,
    COUNT(*) FILTER (WHERE resolved = FALSE) AS unresolved_count
FROM launch_risks
WHERE launch_id = 1
GROUP BY severity
ORDER BY severity;

-- 6. Identify critical risks.

SELECT
    risk_code,
    description,
    probability,
    impact,
    severity,
    mitigation
FROM launch_risks
WHERE launch_id = 1
  AND resolved = FALSE
  AND severity IN ('HIGH', 'CRITICAL')
ORDER BY probability * impact DESC;

-- 7. Stakeholder workload reporting.

SELECT *
FROM stakeholder_workload
ORDER BY overdue_tasks DESC, assigned_tasks DESC;

-- 8. Evaluate readiness.

SELECT *
FROM evaluate_launch_readiness(1);

-- 9. Check readiness gate evidence.

SELECT
    gate_code,
    gate_name,
    mandatory,
    status,
    evaluator_id,
    evidence,
    evaluated_at
FROM readiness_gates
WHERE launch_id = 1
ORDER BY gate_code;

-- 10. Identify overdue tasks.

SELECT
    task_code,
    task_name,
    due_date,
    status,
    owner_id
FROM launch_tasks
WHERE due_date < CURRENT_DATE
  AND status <> 'COMPLETED'
ORDER BY due_date;

-- 11. Launch event history.

SELECT
    event_type,
    event_details,
    occurred_at
FROM launch_audit
WHERE launch_id = 1
ORDER BY occurred_at DESC;

-- ============================================================
-- EXAMPLE OF TRANSACTIONAL TASK PROCESSING
-- ============================================================

-- T6 cannot be completed until T5 is completed.
-- The transaction below demonstrates failure handling.

BEGIN;

SAVEPOINT before_task_update;

-- This update should fail because the dependency is incomplete.
UPDATE launch_tasks
SET status = 'COMPLETED',
    completion_percentage = 100
WHERE launch_id = 1
  AND task_code = 'T6';

-- If an exception occurs, the client must roll back this transaction.
-- To demonstrate a successful alternative, first complete T5 and then T6.

ROLLBACK TO SAVEPOINT before_task_update;

-- Complete T5. Its prerequisite tasks are completed.
UPDATE launch_tasks
SET status = 'COMPLETED',
    completion_percentage = 100
WHERE launch_id = 1
  AND task_code = 'T5';

-- T6 can now be completed.
UPDATE launch_tasks
SET status = 'COMPLETED',
    completion_percentage = 100
WHERE launch_id = 1
  AND task_code = 'T6';

COMMIT;

-- ============================================================
-- FINAL READINESS AND APPROVAL WORKFLOW
-- ============================================================

-- Confirm that all launch tasks, risks and mandatory gates satisfy policy.

SELECT *
FROM evaluate_launch_readiness(1);

-- If the result is ready, authorize the launch.
-- Run this procedure in its own transaction.

BEGIN;

CALL approve_launch(1, 1);

COMMIT;

-- Execute the approved release.
-- This operation checks approval, release date and readiness again.

BEGIN;

CALL execute_launch(1);

COMMIT;

-- Final operational report.

SELECT *
FROM launch_overview
WHERE launch_id = 1;

SELECT
    launch_id,
    status,
    target_release_date,
    actual_release_date,
    updated_at
FROM launches
WHERE launch_id = 1;

SELECT
    event_type,
    event_details,
    occurred_at
FROM launch_audit
WHERE launch_id = 1
ORDER BY audit_id;

-- ============================================================
-- POLICY AND INTEGRITY VALIDATION EXAMPLES
-- ============================================================

-- The following statements are intentionally invalid.
-- Execute separately to observe the corresponding constraint errors.

-- Invalid probability:
-- INSERT INTO launch_risks (
--     launch_id, risk_code, description, probability,
--     impact, mitigation, owner_id
-- )
-- VALUES (1, 'INVALID', 'Invalid risk', 8, 2, 'Mitigation', 1);

-- Invalid rollout percentage:
-- UPDATE launch_strategies
-- SET rollout_percentage = 150
-- WHERE strategy_id = 1;

-- Circular dependency:
-- INSERT INTO task_dependencies (task_id, depends_on_task_id)
-- VALUES (1, 6);
-- This is rejected if it introduces a dependency cycle.

-- Unauthorized approver:
-- CALL approve_launch(1, 2);

-- Launch without approval:
-- UPDATE launches SET status = 'LAUNCHED'
-- WHERE launch_id = 1;
-- Direct state enforcement should be restricted in production
-- through database permissions and controlled procedures.

-- ============================================================
-- END OF PRODUCT LAUNCH DATABASE
-- ============================================================
