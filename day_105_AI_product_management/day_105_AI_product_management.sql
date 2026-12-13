/*
 * AI PRODUCT MANAGEMENT
 * ML PRODUCT READINESS ASSESSMENT
 *
 * PostgreSQL 15+
 *
 * Features:
 * 1. Data requirement validation
 * 2. Model evaluation
 * 3. Baseline comparison
 * 4. Data drift assessment
 * 5. Latency assessment
 * 6. Fairness assessment
 * 7. Privacy and operational readiness
 * 8. Persistent assessment history
 */

CREATE SCHEMA IF NOT EXISTS ai_product_management;

SET search_path TO ai_product_management, public;


-- -----------------------------------------------------
-- 1. Assessment storage
-- -----------------------------------------------------

CREATE TABLE IF NOT EXISTS readiness_assessments (
    assessment_id BIGINT GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    product_name VARCHAR(150) NOT NULL,

    data_rows BIGINT NOT NULL,

    missing_rate NUMERIC(6,5) NOT NULL,

    label_coverage NUMERIC(6,5) NOT NULL,

    baseline_auc NUMERIC(6,5) NOT NULL,

    candidate_auc NUMERIC(6,5) NOT NULL,

    drift_score NUMERIC(6,5) NOT NULL,

    latency_ms NUMERIC(12,3) NOT NULL,

    fairness_gap NUMERIC(6,5) NOT NULL,

    monitoring_enabled BOOLEAN NOT NULL,

    privacy_approved BOOLEAN NOT NULL,

    rollback_enabled BOOLEAN NOT NULL,

    readiness_score SMALLINT NOT NULL,

    readiness_decision VARCHAR(40) NOT NULL,

    assessed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_product_name
        CHECK (
            length(trim(product_name)) BETWEEN 1 AND 150
        ),

    CONSTRAINT valid_data_rows
        CHECK (data_rows >= 0),

    CONSTRAINT valid_missing_rate
        CHECK (missing_rate BETWEEN 0 AND 1),

    CONSTRAINT valid_label_coverage
        CHECK (label_coverage BETWEEN 0 AND 1),

    CONSTRAINT valid_baseline_auc
        CHECK (baseline_auc BETWEEN 0 AND 1),

    CONSTRAINT valid_candidate_auc
        CHECK (candidate_auc BETWEEN 0 AND 1),

    CONSTRAINT valid_drift_score
        CHECK (drift_score BETWEEN 0 AND 1),

    CONSTRAINT valid_latency
        CHECK (latency_ms >= 0),

    CONSTRAINT valid_fairness_gap
        CHECK (fairness_gap BETWEEN 0 AND 1),

    CONSTRAINT valid_readiness_score
        CHECK (readiness_score BETWEEN 0 AND 11),

    CONSTRAINT valid_decision
        CHECK (
            readiness_decision IN (
                'READY_FOR_CONTROLLED_RELEASE',
                'CONDITIONAL_RELEASE',
                'NOT_READY'
            )
        )
);


-- -----------------------------------------------------
-- 2. Assessment function
-- -----------------------------------------------------

CREATE OR REPLACE FUNCTION assess_ai_product(
    p_product_name VARCHAR,
    p_data_rows BIGINT,
    p_missing_rate NUMERIC,
    p_label_coverage NUMERIC,
    p_baseline_auc NUMERIC,
    p_candidate_auc NUMERIC,
    p_drift_score NUMERIC,
    p_latency_ms NUMERIC,
    p_fairness_gap NUMERIC,
    p_monitoring_enabled BOOLEAN,
    p_privacy_approved BOOLEAN,
    p_rollback_enabled BOOLEAN
)
RETURNS TABLE (
    assessment_id BIGINT,
    product_name VARCHAR,
    readiness_score SMALLINT,
    total_checks SMALLINT,
    readiness_decision VARCHAR,
    failed_checks TEXT[],
    assessed_at TIMESTAMPTZ
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_score SMALLINT := 0;
    v_failed TEXT[] := ARRAY[]::TEXT[];
    v_decision VARCHAR(40);
    v_id BIGINT;
    v_assessed_at TIMESTAMPTZ;
    v_critical_ready BOOLEAN;
BEGIN

    -- Validate product identity.
    IF p_product_name IS NULL
       OR length(trim(p_product_name)) NOT BETWEEN 1 AND 150 THEN
        RAISE EXCEPTION 'Invalid product name.';
    END IF;

    -- Validate record volume.
    IF p_data_rows IS NULL OR p_data_rows < 0 THEN
        RAISE EXCEPTION 'Data rows must be non-negative.';
    END IF;

    -- Validate bounded metrics.
    IF p_missing_rate IS NULL
       OR p_label_coverage IS NULL
       OR p_baseline_auc IS NULL
       OR p_candidate_auc IS NULL
       OR p_drift_score IS NULL
       OR p_fairness_gap IS NULL THEN
        RAISE EXCEPTION 'Assessment metrics cannot be NULL.';
    END IF;

    IF p_missing_rate NOT BETWEEN 0 AND 1
       OR p_label_coverage NOT BETWEEN 0 AND 1
       OR p_baseline_auc NOT BETWEEN 0 AND 1
       OR p_candidate_auc NOT BETWEEN 0 AND 1
       OR p_drift_score NOT BETWEEN 0 AND 1
       OR p_fairness_gap NOT BETWEEN 0 AND 1 THEN
        RAISE EXCEPTION 'Rates and scores must be between 0 and 1.';
    END IF;

    IF p_latency_ms IS NULL OR p_latency_ms < 0 THEN
        RAISE EXCEPTION 'Latency must be non-negative.';
    END IF;

    IF p_monitoring_enabled IS NULL
       OR p_privacy_approved IS NULL
       OR p_rollback_enabled IS NULL THEN
        RAISE EXCEPTION 'Operational approval fields cannot be NULL.';
    END IF;


    -- Check 1: Data volume.
    IF p_data_rows >= 1000 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Collect at least 1,000 representative records.'
        );
    END IF;


    -- Check 2: Data completeness.
    IF p_missing_rate <= 0.10 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Reduce missing data to 10% or less.'
        );
    END IF;


    -- Check 3: Label coverage.
    IF p_label_coverage >= 0.80 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Improve labeled-data coverage to at least 80%.'
        );
    END IF;


    -- Check 4: Model performance.
    IF p_candidate_auc >= 0.75 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Improve candidate model AUC to at least 0.75.'
        );
    END IF;


    -- Check 5: Baseline comparison.
    IF p_candidate_auc >= p_baseline_auc THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Investigate candidate performance against baseline.'
        );
    END IF;


    -- Check 6: Data drift.
    IF p_drift_score <= 0.15 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Investigate and mitigate data drift.'
        );
    END IF;


    -- Check 7: Inference latency.
    IF p_latency_ms <= 500 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Optimize inference latency to 500 ms or less.'
        );
    END IF;


    -- Check 8: Fairness.
    IF p_fairness_gap <= 0.10 THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Investigate subgroup performance disparities.'
        );
    END IF;


    -- Check 9: Monitoring.
    IF p_monitoring_enabled THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Implement production monitoring.'
        );
    END IF;


    -- Check 10: Privacy approval.
    IF p_privacy_approved THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Complete privacy and data protection review.'
        );
    END IF;


    -- Check 11: Rollback readiness.
    IF p_rollback_enabled THEN
        v_score := v_score + 1;
    ELSE
        v_failed := array_append(
            v_failed,
            'Implement and test model rollback procedures.'
        );
    END IF;


    -- Critical release gates.
    v_critical_ready :=
        p_candidate_auc >= 0.75
        AND p_monitoring_enabled
        AND p_privacy_approved
        AND p_rollback_enabled;


    -- Release recommendation.
    IF v_score >= 9 AND v_critical_ready THEN
        v_decision := 'READY_FOR_CONTROLLED_RELEASE';

    ELSIF v_score >= 6 THEN
        v_decision := 'CONDITIONAL_RELEASE';

    ELSE
        v_decision := 'NOT_READY';
    END IF;


    -- Persist assessment.
    INSERT INTO readiness_assessments (
        product_name,
        data_rows,
        missing_rate,
        label_coverage,
        baseline_auc,
        candidate_auc,
        drift_score,
        latency_ms,
        fairness_gap,
        monitoring_enabled,
        privacy_approved,
        rollback_enabled,
        readiness_score,
        readiness_decision
    )
    VALUES (
        trim(p_product_name),
        p_data_rows,
        p_missing_rate,
        p_label_coverage,
        p_baseline_auc,
        p_candidate_auc,
        p_drift_score,
        p_latency_ms,
        p_fairness_gap,
        p_monitoring_enabled,
        p_privacy_approved,
        p_rollback_enabled,
        v_score,
        v_decision
    )
    RETURNING
        readiness_assessments.assessment_id,
        readiness_assessments.assessed_at
    INTO v_id, v_assessed_at;


    RETURN QUERY
    SELECT
        v_id,
        trim(p_product_name)::VARCHAR,
        v_score,
        11::SMALLINT,
        v_decision,
        v_failed,
        v_assessed_at;

END;
$$;


-- -----------------------------------------------------
-- 3. Example assessment
-- -----------------------------------------------------

SELECT *
FROM assess_ai_product(
    'Enterprise AI Assistant',
    50000,
    0.05,
    0.95,
    0.78,
    0.89,
    0.08,
    250,
    0.06,
    TRUE,
    TRUE,
    TRUE
);


-- -----------------------------------------------------
-- 4. Assessment history
-- -----------------------------------------------------

SELECT
    assessment_id,
    product_name,
    readiness_score,
    readiness_decision,
    assessed_at
FROM readiness_assessments
ORDER BY assessed_at DESC;


-- -----------------------------------------------------
-- 5. Product readiness summary
-- -----------------------------------------------------

SELECT
    readiness_decision,
    COUNT(*) AS assessment_count,
    ROUND(AVG(readiness_score), 2) AS average_score
FROM readiness_assessments
GROUP BY readiness_decision
ORDER BY assessment_count DESC;


-- -----------------------------------------------------
-- 6. Indexes for assessment history
-- -----------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_assessment_product
    ON readiness_assessments(product_name);

CREATE INDEX IF NOT EXISTS idx_assessment_decision
    ON readiness_assessments(readiness_decision);

CREATE INDEX IF NOT EXISTS idx_assessment_date
    ON readiness_assessments(assessed_at DESC);
