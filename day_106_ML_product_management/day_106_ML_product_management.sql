/*
 * ML PRODUCT MANAGEMENT LIFECYCLE
 *
 * PostgreSQL implementation:
 * - Dataset management
 * - Logistic regression training
 * - Model validation
 * - Inference
 * - Deployment approval
 * - Production monitoring
 *
 * Execute using:
 * psql -U postgres -d ml_management -f ml_product_management.sql
 *
 * The script is self-contained and uses PL/pgSQL.
 */

BEGIN;

CREATE SCHEMA IF NOT EXISTS ml_product;

SET search_path TO ml_product, public;

-- =========================================================
-- 1. DATASET MANAGEMENT
-- =========================================================

CREATE TABLE IF NOT EXISTS samples (
    sample_id INTEGER PRIMARY KEY,
    x1 DOUBLE PRECISION NOT NULL,
    x2 DOUBLE PRECISION NOT NULL,
    actual_label SMALLINT NOT NULL,
    dataset_type VARCHAR(20) NOT NULL,

    CONSTRAINT valid_x1 CHECK (
        x1 BETWEEN 0 AND 1
    ),

    CONSTRAINT valid_x2 CHECK (
        x2 BETWEEN 0 AND 1
    ),

    CONSTRAINT valid_label CHECK (
        actual_label IN (0, 1)
    ),

    CONSTRAINT valid_dataset_type CHECK (
        dataset_type IN (
            'TRAIN',
            'VALIDATION',
            'MONITORING'
        )
    )
);

-- =========================================================
-- 2. MODEL REGISTRY
-- =========================================================

CREATE TABLE IF NOT EXISTS model_registry (
    model_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    model_version VARCHAR(30) NOT NULL UNIQUE,

    weight_1 DOUBLE PRECISION NOT NULL DEFAULT 0,
    weight_2 DOUBLE PRECISION NOT NULL DEFAULT 0,
    bias DOUBLE PRECISION NOT NULL DEFAULT 0,

    training_loss DOUBLE PRECISION,

    learning_rate DOUBLE PRECISION NOT NULL,
    epochs INTEGER NOT NULL,
    deployment_threshold DOUBLE PRECISION NOT NULL,

    model_status VARCHAR(20) NOT NULL DEFAULT 'CREATED',

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deployed_at TIMESTAMPTZ,

    CONSTRAINT valid_learning_rate CHECK (
        learning_rate > 0 AND learning_rate <= 1
    ),

    CONSTRAINT valid_epochs CHECK (
        epochs > 0 AND epochs <= 100000
    ),

    CONSTRAINT valid_threshold CHECK (
        deployment_threshold BETWEEN 0 AND 1
    ),

    CONSTRAINT valid_model_status CHECK (
        model_status IN (
            'CREATED',
            'TRAINED',
            'APPROVED',
            'REJECTED'
        )
    )
);

-- =========================================================
-- 3. MODEL METRICS
-- =========================================================

CREATE TABLE IF NOT EXISTS model_metrics (
    metric_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    model_id BIGINT NOT NULL
        REFERENCES model_registry(model_id),

    evaluation_type VARCHAR(20) NOT NULL,

    accuracy DOUBLE PRECISION NOT NULL,
    precision_score DOUBLE PRECISION NOT NULL,
    recall_score DOUBLE PRECISION NOT NULL,
    f1_score DOUBLE PRECISION NOT NULL,
    log_loss DOUBLE PRECISION NOT NULL,

    true_positive INTEGER NOT NULL,
    true_negative INTEGER NOT NULL,
    false_positive INTEGER NOT NULL,
    false_negative INTEGER NOT NULL,

    evaluated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_evaluation_type CHECK (
        evaluation_type IN ('VALIDATION', 'MONITORING')
    ),

    CONSTRAINT valid_metrics CHECK (
        accuracy BETWEEN 0 AND 1
        AND precision_score BETWEEN 0 AND 1
        AND recall_score BETWEEN 0 AND 1
        AND f1_score BETWEEN 0 AND 1
        AND log_loss >= 0
    )
);

-- =========================================================
-- 4. PREDICTION LOG
-- =========================================================

CREATE TABLE IF NOT EXISTS prediction_log (
    prediction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    model_id BIGINT NOT NULL
        REFERENCES model_registry(model_id),

    x1 DOUBLE PRECISION NOT NULL,
    x2 DOUBLE PRECISION NOT NULL,

    predicted_probability DOUBLE PRECISION NOT NULL,
    predicted_label SMALLINT NOT NULL,

    predicted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_probability CHECK (
        predicted_probability BETWEEN 0 AND 1
    ),

    CONSTRAINT valid_prediction CHECK (
        predicted_label IN (0, 1)
    )
);

-- =========================================================
-- 5. MONITORING ALERTS
-- =========================================================

CREATE TABLE IF NOT EXISTS monitoring_alerts (
    alert_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    model_id BIGINT NOT NULL
        REFERENCES model_registry(model_id),

    alert_message TEXT NOT NULL,
    severity VARCHAR(20) NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_severity CHECK (
        severity IN ('INFO', 'WARNING', 'CRITICAL')
    )
);

-- =========================================================
-- 6. GENERATE DETERMINISTIC DATA
-- =========================================================

INSERT INTO samples (
    sample_id,
    x1,
    x2,
    actual_label,
    dataset_type
)
SELECT
    i,
    (i % 10)::DOUBLE PRECISION / 10.0,
    ((i * 7) % 11)::DOUBLE PRECISION / 10.0,

    CASE
        WHEN 1.4 * ((i % 10)::DOUBLE PRECISION / 10.0)
           + 0.9 * (((i * 7) % 11)::DOUBLE PRECISION / 10.0)
           > 1.0
        THEN 1
        ELSE 0
    END,

    CASE
        WHEN i < 30 THEN 'TRAIN'
        WHEN i < 40 THEN 'VALIDATION'
        ELSE 'MONITORING'
    END

FROM generate_series(0, 49) AS i

ON CONFLICT (sample_id) DO UPDATE SET
    x1 = EXCLUDED.x1,
    x2 = EXCLUDED.x2,
    actual_label = EXCLUDED.actual_label,
    dataset_type = EXCLUDED.dataset_type;

-- =========================================================
-- 7. NUMERICALLY STABLE SIGMOID
-- =========================================================

CREATE OR REPLACE FUNCTION sigmoid(value DOUBLE PRECISION)
RETURNS DOUBLE PRECISION
LANGUAGE SQL
IMMUTABLE
STRICT
AS $$
    SELECT CASE
        WHEN value >= 0 THEN
            1.0 / (1.0 + EXP(-LEAST(value, 700.0)))
        ELSE
            EXP(GREATEST(value, -700.0)) /
            (1.0 + EXP(GREATEST(value, -700.0)))
    END;
$$;

-- =========================================================
-- 8. TRAINING FUNCTION
-- =========================================================

CREATE OR REPLACE FUNCTION train_model(
    p_version VARCHAR(30),
    p_learning_rate DOUBLE PRECISION DEFAULT 0.5,
    p_epochs INTEGER DEFAULT 500,
    p_threshold DOUBLE PRECISION DEFAULT 0.80
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_model_id BIGINT;

    v_w1 DOUBLE PRECISION := 0;
    v_w2 DOUBLE PRECISION := 0;
    v_bias DOUBLE PRECISION := 0;

    v_g1 DOUBLE PRECISION;
    v_g2 DOUBLE PRECISION;
    v_gb DOUBLE PRECISION;

    v_count INTEGER;
    v_epoch INTEGER;
    v_error DOUBLE PRECISION;
    v_probability DOUBLE PRECISION;
    v_loss DOUBLE PRECISION := 0;
    v_epsilon DOUBLE PRECISION := 1e-12;

    r RECORD;
BEGIN
    IF p_version IS NULL OR LENGTH(TRIM(p_version)) = 0 THEN
        RAISE EXCEPTION 'Model version is required.';
    END IF;

    IF p_learning_rate <= 0 OR p_learning_rate > 1
       OR p_epochs <= 0 OR p_epochs > 100000
       OR p_threshold < 0 OR p_threshold > 1 THEN
        RAISE EXCEPTION 'Invalid training configuration.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM model_registry
        WHERE model_version = p_version
    ) THEN
        RAISE EXCEPTION 'Model version already exists.';
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM samples
    WHERE dataset_type = 'TRAIN';

    IF v_count = 0 THEN
        RAISE EXCEPTION 'Training dataset is empty.';
    END IF;

    INSERT INTO model_registry (
        model_version,
        learning_rate,
        epochs,
        deployment_threshold
    )
    VALUES (
        p_version,
        p_learning_rate,
        p_epochs,
        p_threshold
    )
    RETURNING model_id INTO v_model_id;

    FOR v_epoch IN 1..p_epochs LOOP
        v_g1 := 0;
        v_g2 := 0;
        v_gb := 0;

        FOR r IN
            SELECT x1, x2, actual_label
            FROM samples
            WHERE dataset_type = 'TRAIN'
            ORDER BY sample_id
        LOOP
            v_probability := sigmoid(
                v_w1 * r.x1 +
                v_w2 * r.x2 +
                v_bias
            );

            v_error := v_probability - r.actual_label;

            v_g1 := v_g1 + v_error * r.x1;
            v_g2 := v_g2 + v_error * r.x2;
            v_gb := v_gb + v_error;
        END LOOP;

        v_w1 := v_w1 - p_learning_rate * v_g1 / v_count;
        v_w2 := v_w2 - p_learning_rate * v_g2 / v_count;
        v_bias := v_bias - p_learning_rate * v_gb / v_count;
    END LOOP;

    -- Calculate training binary cross-entropy.
    v_loss := 0;

    FOR r IN
        SELECT x1, x2, actual_label
        FROM samples
        WHERE dataset_type = 'TRAIN'
    LOOP
        v_probability := sigmoid(
            v_w1 * r.x1 +
            v_w2 * r.x2 +
            v_bias
        );

        v_probability := GREATEST(
            v_epsilon,
            LEAST(1.0 - v_epsilon, v_probability)
        );

        v_loss := v_loss -
            r.actual_label * LN(v_probability) -
            (1 - r.actual_label) * LN(1.0 - v_probability);
    END LOOP;

    v_loss := v_loss / v_count;

    UPDATE model_registry
    SET
        weight_1 = v_w1,
        weight_2 = v_w2,
        bias = v_bias,
        training_loss = v_loss,
        model_status = 'TRAINED'
    WHERE model_id = v_model_id;

    RETURN v_model_id;
END;
$$;

-- =========================================================
-- 9. EVALUATION FUNCTION
-- =========================================================

CREATE OR REPLACE FUNCTION evaluate_model(
    p_model_id BIGINT,
    p_dataset_type VARCHAR(20)
)
RETURNS TABLE (
    accuracy DOUBLE PRECISION,
    precision_score DOUBLE PRECISION,
    recall_score DOUBLE PRECISION,
    f1_score DOUBLE PRECISION,
    log_loss DOUBLE PRECISION,
    tp BIGINT,
    tn BIGINT,
    fp BIGINT,
    fn BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_w1 DOUBLE PRECISION;
    v_w2 DOUBLE PRECISION;
    v_bias DOUBLE PRECISION;

    v_tp BIGINT := 0;
    v_tn BIGINT := 0;
    v_fp BIGINT := 0;
    v_fn BIGINT := 0;

    v_count BIGINT;
    v_loss DOUBLE PRECISION := 0;
    v_probability DOUBLE PRECISION;
    v_prediction INTEGER;

    v_precision DOUBLE PRECISION;
    v_recall DOUBLE PRECISION;
    v_accuracy DOUBLE PRECISION;
    v_f1 DOUBLE PRECISION;

    v_epsilon DOUBLE PRECISION := 1e-12;

    r RECORD;
BEGIN
    IF p_dataset_type NOT IN ('VALIDATION', 'MONITORING') THEN
        RAISE EXCEPTION 'Invalid evaluation dataset.';
    END IF;

    SELECT weight_1, weight_2, bias
    INTO v_w1, v_w2, v_bias
    FROM model_registry
    WHERE model_id = p_model_id
      AND model_status IN ('TRAINED', 'APPROVED');

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Trained model not found.';
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM samples
    WHERE dataset_type = p_dataset_type;

    IF v_count = 0 THEN
        RAISE EXCEPTION 'Evaluation dataset is empty.';
    END IF;

    FOR r IN
        SELECT x1, x2, actual_label
        FROM samples
        WHERE dataset_type = p_dataset_type
        ORDER BY sample_id
    LOOP
        v_probability := sigmoid(
            v_w1 * r.x1 +
            v_w2 * r.x2 +
            v_bias
        );

        v_prediction := CASE
            WHEN v_probability >= 0.5 THEN 1
            ELSE 0
        END;

        IF v_prediction = 1 AND r.actual_label = 1 THEN
            v_tp := v_tp + 1;
        ELSIF v_prediction = 0 AND r.actual_label = 0 THEN
            v_tn := v_tn + 1;
        ELSIF v_prediction = 1 AND r.actual_label = 0 THEN
            v_fp := v_fp + 1;
        ELSE
            v_fn := v_fn + 1;
        END IF;

        v_probability := GREATEST(
            v_epsilon,
            LEAST(1.0 - v_epsilon, v_probability)
        );

        v_loss := v_loss -
            r.actual_label * LN(v_probability) -
            (1 - r.actual_label) * LN(1.0 - v_probability);
    END LOOP;

    v_accuracy := (v_tp + v_tn)::DOUBLE PRECISION / v_count;

    v_precision := CASE
        WHEN v_tp + v_fp = 0 THEN 0
        ELSE v_tp::DOUBLE PRECISION / (v_tp + v_fp)
    END;

    v_recall := CASE
        WHEN v_tp + v_fn = 0 THEN 0
        ELSE v_tp::DOUBLE PRECISION / (v_tp + v_fn)
    END;

    v_f1 := CASE
        WHEN v_precision + v_recall = 0 THEN 0
        ELSE 2.0 * v_precision * v_recall /
             (v_precision + v_recall)
    END;

    accuracy := v_accuracy;
    precision_score := v_precision;
    recall_score := v_recall;
    f1_score := v_f1;
    log_loss := v_loss / v_count;

    tp := v_tp;
    tn := v_tn;
    fp := v_fp;
    fn := v_fn;

    RETURN NEXT;
END;
$$;

-- =========================================================
-- 10. VALIDATION AND DEPLOYMENT
-- =========================================================

CREATE OR REPLACE FUNCTION validate_and_deploy(
    p_model_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
DECLARE
    v_threshold DOUBLE PRECISION;
    v_accuracy DOUBLE PRECISION;
    v_precision DOUBLE PRECISION;
    v_recall DOUBLE PRECISION;
    v_f1 DOUBLE PRECISION;
    v_loss DOUBLE PRECISION;

    v_tp BIGINT;
    v_tn BIGINT;
    v_fp BIGINT;
    v_fn BIGINT;

    v_approved BOOLEAN;
BEGIN
    SELECT deployment_threshold
    INTO v_threshold
    FROM model_registry
    WHERE model_id = p_model_id
      AND model_status = 'TRAINED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Model is not ready for validation.';
    END IF;

    SELECT *
    INTO v_accuracy, v_precision, v_recall, v_f1,
         v_loss, v_tp, v_tn, v_fp, v_fn
    FROM evaluate_model(p_model_id, 'VALIDATION');

    INSERT INTO model_metrics (
        model_id,
        evaluation_type,
        accuracy,
        precision_score,
        recall_score,
        f1_score,
        log_loss,
        true_positive,
        true_negative,
        false_positive,
        false_negative
    )
    VALUES (
        p_model_id,
        'VALIDATION',
        v_accuracy,
        v_precision,
        v_recall,
        v_f1,
        v_loss,
        v_tp::INTEGER,
        v_tn::INTEGER,
        v_fp::INTEGER,
        v_fn::INTEGER
    );

    v_approved :=
        v_accuracy >= v_threshold
        AND v_f1 >= v_threshold;

    UPDATE model_registry
    SET
        model_status = CASE
            WHEN v_approved THEN 'APPROVED'
            ELSE 'REJECTED'
        END,
        deployed_at = CASE
            WHEN v_approved THEN NOW()
            ELSE NULL
        END
    WHERE model_id = p_model_id;

    IF NOT v_approved THEN
        INSERT INTO monitoring_alerts (
            model_id,
            alert_message,
            severity
        )
        VALUES (
            p_model_id,
            'Model failed validation deployment criteria.',
            'WARNING'
        );
    END IF;

    RETURN v_approved;
END;
$$;

-- =========================================================
-- 11. PRODUCTION INFERENCE
-- =========================================================

CREATE OR REPLACE FUNCTION run_inference(
    p_model_id BIGINT,
    p_x1 DOUBLE PRECISION,
    p_x2 DOUBLE PRECISION
)
RETURNS TABLE (
    predicted_label INTEGER,
    predicted_probability DOUBLE PRECISION
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_w1 DOUBLE PRECISION;
    v_w2 DOUBLE PRECISION;
    v_bias DOUBLE PRECISION;
    v_probability DOUBLE PRECISION;
BEGIN
    IF p_x1 IS NULL OR p_x2 IS NULL
       OR NOT (p_x1 BETWEEN 0 AND 1)
       OR NOT (p_x2 BETWEEN 0 AND 1) THEN
        RAISE EXCEPTION 'Invalid inference features.';
    END IF;

    SELECT weight_1, weight_2, bias
    INTO v_w1, v_w2, v_bias
    FROM model_registry
    WHERE model_id = p_model_id
      AND model_status = 'APPROVED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Model is not approved for inference.';
    END IF;

    v_probability := sigmoid(
        v_w1 * p_x1 +
        v_w2 * p_x2 +
        v_bias
    );

    predicted_probability := v_probability;

    predicted_label := CASE
        WHEN v_probability >= 0.5 THEN 1
        ELSE 0
    END;

    INSERT INTO prediction_log (
        model_id,
        x1,
        x2,
        predicted_probability,
        predicted_label
    )
    VALUES (
        p_model_id,
        p_x1,
        p_x2,
        v_probability,
        predicted_label
    );

    RETURN NEXT;
END;
$$;

-- =========================================================
-- 12. PRODUCTION MONITORING
-- =========================================================

CREATE OR REPLACE FUNCTION monitor_model(
    p_model_id BIGINT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_threshold DOUBLE PRECISION;

    v_accuracy DOUBLE PRECISION;
    v_precision DOUBLE PRECISION;
    v_recall DOUBLE PRECISION;
    v_f1 DOUBLE PRECISION;
    v_loss DOUBLE PRECISION;

    v_tp BIGINT;
    v_tn BIGINT;
    v_fp BIGINT;
    v_fn BIGINT;
BEGIN
    SELECT deployment_threshold
    INTO v_threshold
    FROM model_registry
    WHERE model_id = p_model_id
      AND model_status = 'APPROVED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Model is not deployed.';
    END IF;

    SELECT *
    INTO v_accuracy, v_precision, v_recall, v_f1,
         v_loss, v_tp, v_tn, v_fp, v_fn
    FROM evaluate_model(p_model_id, 'MONITORING');

    INSERT INTO model_metrics (
        model_id,
        evaluation_type,
        accuracy,
        precision_score,
        recall_score,
        f1_score,
        log_loss,
        true_positive,
        true_negative,
        false_positive,
        false_negative
    )
    VALUES (
        p_model_id,
        'MONITORING',
        v_accuracy,
        v_precision,
        v_recall,
        v_f1,
        v_loss,
        v_tp::INTEGER,
        v_tn::INTEGER,
        v_fp::INTEGER,
        v_fn::INTEGER
    );

    IF v_accuracy < v_threshold THEN
        INSERT INTO monitoring_alerts (
            model_id,
            alert_message,
            severity
        )
        VALUES (
            p_model_id,
            'Production accuracy is below threshold.',
            'WARNING'
        );
    END IF;

    IF v_f1 < v_threshold THEN
        INSERT INTO monitoring_alerts (
            model_id,
            alert_message,
            severity
        )
        VALUES (
            p_model_id,
            'Production F1 score is below threshold.',
            'WARNING'
        );
    END IF;
END;
$$;

-- =========================================================
-- 13. EXECUTE COMPLETE ML LIFECYCLE
-- =========================================================

DO $$
DECLARE
    v_model_id BIGINT;
    v_deployed BOOLEAN;
BEGIN
    v_model_id := train_model(
        '1.0.0',
        0.5,
        500,
        0.80
    );

    RAISE NOTICE 'Model ID: %', v_model_id;

    v_deployed := validate_and_deploy(v_model_id);

    RAISE NOTICE 'Deployment approved: %', v_deployed;

    IF v_deployed THEN
        PERFORM *
        FROM run_inference(v_model_id, 0.8, 0.7);

        PERFORM monitor_model(v_model_id);
    END IF;
END;
$$;

-- =========================================================
-- 14. RESULTS
-- =========================================================

SELECT
    model_id,
    model_version,
    weight_1,
    weight_2,
    bias,
    training_loss,
    model_status,
    created_at,
    deployed_at
FROM model_registry
ORDER BY model_id;

SELECT
    evaluation_type,
    accuracy,
    precision_score,
    recall_score,
    f1_score,
    log_loss,
    true_positive,
    true_negative,
    false_positive,
    false_negative,
    evaluated_at
FROM model_metrics
ORDER BY metric_id;

SELECT
    prediction_id,
    model_id,
    predicted_probability,
    predicted_label,
    predicted_at
FROM prediction_log
ORDER BY prediction_id;

SELECT
    alert_id,
    model_id,
    alert_message,
    severity,
    created_at
FROM monitoring_alerts
ORDER BY alert_id;

COMMIT;
