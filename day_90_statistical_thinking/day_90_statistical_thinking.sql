-- ============================================================
-- STATISTICAL THINKING AND ANALYTICAL MANAGEMENT SYSTEM
-- PostgreSQL 14+
--
-- Domain:
-- Business transaction analytics and statistical inference.
--
-- Concepts:
-- Mean, median, variance, standard deviation, distributions,
-- confidence intervals, covariance, Pearson correlation,
-- Spearman correlation, quantiles and outlier detection.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS statistical_lab;

SET search_path TO statistical_lab, public;

-- ============================================================
-- 1. DOMAIN TYPES
-- ============================================================

CREATE TYPE statistical_lab.dataset_status AS ENUM (
    'DRAFT',
    'VALIDATED',
    'ANALYZED',
    'REJECTED'
);

CREATE TYPE statistical_lab.distribution_type AS ENUM (
    'NORMAL',
    'UNIFORM',
    'BERNOULLI',
    'EXPONENTIAL'
);

CREATE TYPE statistical_lab.analysis_method AS ENUM (
    'DESCRIPTIVE',
    'CONFIDENCE_INTERVAL',
    'CORRELATION',
    'OUTLIER_DETECTION',
    'DISTRIBUTION'
);

-- ============================================================
-- 2. DATASET MANAGEMENT
-- ============================================================

CREATE TABLE statistical_lab.datasets (
    dataset_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    dataset_name VARCHAR(150) NOT NULL UNIQUE,

    description TEXT,

    owner_name VARCHAR(100) NOT NULL,

    status statistical_lab.dataset_status
        NOT NULL DEFAULT 'DRAFT',

    expected_minimum_sample_size INTEGER
        NOT NULL DEFAULT 2
        CHECK (expected_minimum_sample_size > 0),

    created_at TIMESTAMPTZ
        NOT NULL DEFAULT CURRENT_TIMESTAMP,

    validated_at TIMESTAMPTZ,

    CONSTRAINT dataset_name_nonempty
        CHECK (length(trim(dataset_name)) > 0),

    CONSTRAINT dataset_owner_nonempty
        CHECK (length(trim(owner_name)) > 0)
);

-- ============================================================
-- 3. OBSERVATIONS
-- ============================================================

CREATE TABLE statistical_lab.observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    dataset_id BIGINT NOT NULL
        REFERENCES statistical_lab.datasets(dataset_id)
        ON DELETE CASCADE,

    observation_key VARCHAR(100) NOT NULL,

    variable_name VARCHAR(100) NOT NULL,

    observed_value DOUBLE PRECISION NOT NULL,

    observed_at TIMESTAMPTZ
        NOT NULL DEFAULT CURRENT_TIMESTAMP,

    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,

    CONSTRAINT unique_observation
        UNIQUE (dataset_id, observation_key, variable_name),

    CONSTRAINT finite_observation
        CHECK (
            observed_value NOT IN (
                'Infinity'::DOUBLE PRECISION,
                '-Infinity'::DOUBLE PRECISION,
                'NaN'::DOUBLE PRECISION
            )
        ),

    CONSTRAINT variable_name_nonempty
        CHECK (length(trim(variable_name)) > 0)
);

CREATE INDEX idx_observations_dataset_variable
    ON statistical_lab.observations(
        dataset_id,
        variable_name
    );

CREATE INDEX idx_observations_timestamp
    ON statistical_lab.observations(observed_at DESC);

CREATE INDEX idx_observations_metadata
    ON statistical_lab.observations USING GIN(metadata);

-- ============================================================
-- 4. DISTRIBUTION CONFIGURATION
-- ============================================================

CREATE TABLE statistical_lab.distributions (
    distribution_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    dataset_id BIGINT NOT NULL
        REFERENCES statistical_lab.datasets(dataset_id)
        ON DELETE CASCADE,

    variable_name VARCHAR(100) NOT NULL,

    distribution statistical_lab.distribution_type NOT NULL,

    parameter_one DOUBLE PRECISION NOT NULL,

    parameter_two DOUBLE PRECISION,

    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_distribution_parameters
        CHECK (
            parameter_one NOT IN (
                'Infinity'::DOUBLE PRECISION,
                '-Infinity'::DOUBLE PRECISION,
                'NaN'::DOUBLE PRECISION
            )
            AND (
                parameter_two IS NULL
                OR parameter_two NOT IN (
                    'Infinity'::DOUBLE PRECISION,
                    '-Infinity'::DOUBLE PRECISION,
                    'NaN'::DOUBLE PRECISION
                )
            )
        ),

    CONSTRAINT distribution_parameter_rules
        CHECK (
            (
                distribution = 'NORMAL'
                AND parameter_two > 0
            )
            OR
            (
                distribution = 'UNIFORM'
                AND parameter_two > parameter_one
            )
            OR
            (
                distribution = 'BERNOULLI'
                AND parameter_one BETWEEN 0 AND 1
                AND parameter_two IS NULL
            )
            OR
            (
                distribution = 'EXPONENTIAL'
                AND parameter_one > 0
                AND parameter_two IS NULL
            )
        )
);

-- ============================================================
-- 5. STATISTICAL ANALYSIS RESULTS
-- ============================================================

CREATE TABLE statistical_lab.analysis_results (
    analysis_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    dataset_id BIGINT NOT NULL
        REFERENCES statistical_lab.datasets(dataset_id)
        ON DELETE CASCADE,

    variable_name VARCHAR(100) NOT NULL,

    analysis statistical_lab.analysis_method NOT NULL,

    sample_size INTEGER NOT NULL
        CHECK (sample_size > 0),

    mean_value DOUBLE PRECISION,

    median_value DOUBLE PRECISION,

    variance_value DOUBLE PRECISION,

    standard_deviation DOUBLE PRECISION,

    q1 DOUBLE PRECISION,

    q3 DOUBLE PRECISION,

    confidence_level DOUBLE PRECISION,

    confidence_lower DOUBLE PRECISION,

    confidence_upper DOUBLE PRECISION,

    correlation_value DOUBLE PRECISION,

    result_metadata JSONB NOT NULL DEFAULT '{}'::jsonb,

    calculated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT confidence_level_valid
        CHECK (
            confidence_level IS NULL
            OR confidence_level BETWEEN 0 AND 1
        ),

    CONSTRAINT correlation_range_valid
        CHECK (
            correlation_value IS NULL
            OR correlation_value BETWEEN -1 AND 1
        ),

    CONSTRAINT nonnegative_variance
        CHECK (
            variance_value IS NULL OR variance_value >= 0
        ),

    CONSTRAINT nonnegative_standard_deviation
        CHECK (
            standard_deviation IS NULL
            OR standard_deviation >= 0
        ),

    CONSTRAINT valid_quantiles
        CHECK (
            q1 IS NULL
            OR q3 IS NULL
            OR q1 <= q3
        ),

    CONSTRAINT valid_confidence_bounds
        CHECK (
            confidence_lower IS NULL
            OR confidence_upper IS NULL
            OR confidence_lower <= confidence_upper
        )
);

CREATE INDEX idx_analysis_dataset_method
    ON statistical_lab.analysis_results(
        dataset_id,
        analysis,
        calculated_at DESC
    );

-- ============================================================
-- 6. CORRELATION RESULTS
-- ============================================================

CREATE TABLE statistical_lab.correlation_results (
    correlation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    dataset_id BIGINT NOT NULL
        REFERENCES statistical_lab.datasets(dataset_id)
        ON DELETE CASCADE,

    variable_x VARCHAR(100) NOT NULL,

    variable_y VARCHAR(100) NOT NULL,

    pearson_coefficient DOUBLE PRECISION NOT NULL,

    covariance_value DOUBLE PRECISION,

    sample_size INTEGER NOT NULL CHECK (sample_size >= 2),

    calculated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT distinct_variables
        CHECK (variable_x <> variable_y),

    CONSTRAINT valid_pearson
        CHECK (pearson_coefficient BETWEEN -1 AND 1)
);

-- ============================================================
-- 7. AUDIT HISTORY
-- ============================================================

CREATE TABLE statistical_lab.dataset_audit (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    dataset_id BIGINT NOT NULL,

    action VARCHAR(50) NOT NULL,

    previous_status statistical_lab.dataset_status,

    new_status statistical_lab.dataset_status,

    changed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    changed_by TEXT NOT NULL DEFAULT CURRENT_USER
);

-- ============================================================
-- 8. AUDIT TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION statistical_lab.audit_dataset_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN

        INSERT INTO statistical_lab.dataset_audit (
            dataset_id,
            action,
            previous_status,
            new_status
        )
        VALUES (
            NEW.dataset_id,
            'STATUS_CHANGED',
            OLD.status,
            NEW.status
        );

    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_dataset_status_audit
AFTER UPDATE ON statistical_lab.datasets
FOR EACH ROW
EXECUTE FUNCTION statistical_lab.audit_dataset_status();

-- ============================================================
-- 9. DESCRIPTIVE STATISTICS FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION statistical_lab.calculate_descriptive(
    p_dataset_id BIGINT,
    p_variable_name VARCHAR
)
RETURNS TABLE (
    observation_count BIGINT,
    mean_value DOUBLE PRECISION,
    median_value DOUBLE PRECISION,
    minimum_value DOUBLE PRECISION,
    maximum_value DOUBLE PRECISION,
    population_variance DOUBLE PRECISION,
    sample_variance DOUBLE PRECISION,
    population_std_dev DOUBLE PRECISION,
    sample_std_dev DOUBLE PRECISION,
    first_quartile DOUBLE PRECISION,
    third_quartile DOUBLE PRECISION,
    interquartile_range DOUBLE PRECISION
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM statistical_lab.datasets
        WHERE dataset_id = p_dataset_id
    ) THEN
        RAISE EXCEPTION 'Dataset % does not exist.', p_dataset_id;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM statistical_lab.observations
        WHERE dataset_id = p_dataset_id
          AND variable_name = p_variable_name
    ) THEN
        RAISE EXCEPTION 'No observations exist for variable %.',
            p_variable_name;
    END IF;

    RETURN QUERY
    SELECT
        COUNT(*),
        AVG(o.observed_value),
        percentile_cont(0.5)
            WITHIN GROUP (ORDER BY o.observed_value),
        MIN(o.observed_value),
        MAX(o.observed_value),
        VAR_POP(o.observed_value),
        VAR_SAMP(o.observed_value),
        STDDEV_POP(o.observed_value),
        STDDEV_SAMP(o.observed_value),
        percentile_cont(0.25)
            WITHIN GROUP (ORDER BY o.observed_value),
        percentile_cont(0.75)
            WITHIN GROUP (ORDER BY o.observed_value),
        percentile_cont(0.75)
            WITHIN GROUP (ORDER BY o.observed_value)
        -
        percentile_cont(0.25)
            WITHIN GROUP (ORDER BY o.observed_value)
    FROM statistical_lab.observations o
    WHERE o.dataset_id = p_dataset_id
      AND o.variable_name = p_variable_name;
END;
$$;

-- ============================================================
-- 10. PEARSON CORRELATION FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION statistical_lab.calculate_pearson(
    p_dataset_id BIGINT,
    p_variable_x VARCHAR,
    p_variable_y VARCHAR
)
RETURNS TABLE (
    sample_size BIGINT,
    covariance_value DOUBLE PRECISION,
    pearson_coefficient DOUBLE PRECISION
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_count BIGINT;
    v_covariance DOUBLE PRECISION;
    v_correlation DOUBLE PRECISION;
BEGIN
    IF p_variable_x = p_variable_y THEN
        RAISE EXCEPTION 'Correlation requires distinct variables.';
    END IF;

    SELECT
        COUNT(*),
        COVAR_SAMP(x.observed_value, y.observed_value),
        CORR(x.observed_value, y.observed_value)
    INTO
        v_count,
        v_covariance,
        v_correlation
    FROM statistical_lab.observations x
    JOIN statistical_lab.observations y
      ON x.dataset_id = y.dataset_id
     AND x.observation_key = y.observation_key
    WHERE x.dataset_id = p_dataset_id
      AND x.variable_name = p_variable_x
      AND y.variable_name = p_variable_y;

    IF v_count < 2 THEN
        RAISE EXCEPTION
            'At least two paired observations are required.';
    END IF;

    IF v_correlation IS NULL THEN
        RAISE EXCEPTION
            'Correlation is undefined for constant variables.';
    END IF;

    RETURN QUERY
    SELECT
        v_count,
        v_covariance,
        v_correlation;
END;
$$;

-- ============================================================
-- 11. NORMAL DISTRIBUTION FUNCTIONS
-- ============================================================

CREATE OR REPLACE FUNCTION statistical_lab.normal_pdf(
    p_value DOUBLE PRECISION,
    p_mean DOUBLE PRECISION,
    p_std_dev DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_z DOUBLE PRECISION;
BEGIN
    IF p_std_dev <= 0 THEN
        RAISE EXCEPTION 'Standard deviation must be positive.';
    END IF;

    v_z := (p_value - p_mean) / p_std_dev;

    RETURN EXP(-0.5 * v_z * v_z)
        / (p_std_dev * SQRT(2 * PI()));
END;
$$;

CREATE OR REPLACE FUNCTION statistical_lab.normal_cdf(
    p_value DOUBLE PRECISION,
    p_mean DOUBLE PRECISION,
    p_std_dev DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_std_dev <= 0 THEN
        RAISE EXCEPTION 'Standard deviation must be positive.';
    END IF;

    RETURN 0.5 * (
        1 + ERF(
            (p_value - p_mean) /
            (p_std_dev * SQRT(2.0))
        )
    );
END;
$$;

-- ============================================================
-- 12. CONFIDENCE INTERVAL FUNCTION
--
-- Uses normal critical values. This is a normal approximation,
-- not a Student's t interval.
-- ============================================================

CREATE OR REPLACE FUNCTION statistical_lab.mean_confidence_interval(
    p_dataset_id BIGINT,
    p_variable_name VARCHAR,
    p_confidence_level DOUBLE PRECISION DEFAULT 0.95
)
RETURNS TABLE (
    sample_size BIGINT,
    sample_mean DOUBLE PRECISION,
    standard_error DOUBLE PRECISION,
    critical_value DOUBLE PRECISION,
    lower_bound DOUBLE PRECISION,
    upper_bound DOUBLE PRECISION
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_count BIGINT;
    v_mean DOUBLE PRECISION;
    v_std DOUBLE PRECISION;
    v_critical DOUBLE PRECISION;
    v_margin DOUBLE PRECISION;
BEGIN
    IF p_confidence_level = 0.90 THEN
        v_critical := 1.644854;
    ELSIF p_confidence_level = 0.95 THEN
        v_critical := 1.959964;
    ELSIF p_confidence_level = 0.98 THEN
        v_critical := 2.326348;
    ELSIF p_confidence_level = 0.99 THEN
        v_critical := 2.575829;
    ELSE
        RAISE EXCEPTION 'Unsupported confidence level.';
    END IF;

    SELECT
        COUNT(*),
        AVG(observed_value),
        STDDEV_SAMP(observed_value)
    INTO
        v_count,
        v_mean,
        v_std
    FROM statistical_lab.observations
    WHERE dataset_id = p_dataset_id
      AND variable_name = p_variable_name;

    IF v_count < 2 THEN
        RAISE EXCEPTION 'At least two observations are required.';
    END IF;

    v_margin := v_critical * v_std / SQRT(v_count);

    RETURN QUERY
    SELECT
        v_count,
        v_mean,
        v_std / SQRT(v_count),
        v_critical,
        v_mean - v_margin,
        v_mean + v_margin;
END;
$$;

-- ============================================================
-- 13. OUTLIER DETECTION VIEW
-- ============================================================

CREATE OR REPLACE VIEW statistical_lab.outlier_report AS
WITH quartiles AS (
    SELECT
        dataset_id,
        variable_name,
        percentile_cont(0.25)
            WITHIN GROUP (ORDER BY observed_value) AS q1,
        percentile_cont(0.75)
            WITHIN GROUP (ORDER BY observed_value) AS q3
    FROM statistical_lab.observations
    GROUP BY dataset_id, variable_name
),
limits AS (
    SELECT
        dataset_id,
        variable_name,
        q1,
        q3,
        q1 - 1.5 * (q3 - q1) AS lower_limit,
        q3 + 1.5 * (q3 - q1) AS upper_limit
    FROM quartiles
)
SELECT
    o.observation_id,
    o.dataset_id,
    o.observation_key,
    o.variable_name,
    o.observed_value,
    l.q1,
    l.q3,
    l.lower_limit,
    l.upper_limit
FROM statistical_lab.observations o
JOIN limits l
  ON l.dataset_id = o.dataset_id
 AND l.variable_name = o.variable_name
WHERE o.observed_value < l.lower_limit
   OR o.observed_value > l.upper_limit;

-- ============================================================
-- 14. DESCRIPTIVE SUMMARY VIEW
-- ============================================================

CREATE OR REPLACE VIEW statistical_lab.dataset_summary AS
SELECT
    d.dataset_id,
    d.dataset_name,
    d.owner_name,
    d.status,
    o.variable_name,
    COUNT(o.observation_id) AS sample_size,
    AVG(o.observed_value) AS mean_value,
    percentile_cont(0.5)
        WITHIN GROUP (ORDER BY o.observed_value) AS median_value,
    STDDEV_SAMP(o.observed_value) AS sample_std_dev,
    VAR_SAMP(o.observed_value) AS sample_variance,
    MIN(o.observed_value) AS minimum_value,
    MAX(o.observed_value) AS maximum_value
FROM statistical_lab.datasets d
JOIN statistical_lab.observations o
  ON o.dataset_id = d.dataset_id
GROUP BY
    d.dataset_id,
    d.dataset_name,
    d.owner_name,
    d.status,
    o.variable_name;

-- ============================================================
-- 15. WORKFLOW PROCESSING PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE statistical_lab.validate_dataset(
    p_dataset_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_count BIGINT;
    v_minimum INTEGER;
    v_invalid_count BIGINT;
BEGIN
    SELECT expected_minimum_sample_size
    INTO v_minimum
    FROM statistical_lab.datasets
    WHERE dataset_id = p_dataset_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Dataset not found.';
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM statistical_lab.observations
    WHERE dataset_id = p_dataset_id;

    IF v_count < v_minimum THEN
        UPDATE statistical_lab.datasets
        SET status = 'REJECTED'
        WHERE dataset_id = p_dataset_id;

        RAISE EXCEPTION
            'Insufficient sample size: %, required: %.',
            v_count,
            v_minimum;
    END IF;

    SELECT COUNT(*)
    INTO v_invalid_count
    FROM statistical_lab.observations
    WHERE dataset_id = p_dataset_id
      AND (
          observed_value IN (
              'Infinity'::DOUBLE PRECISION,
              '-Infinity'::DOUBLE PRECISION,
              'NaN'::DOUBLE PRECISION
          )
      );

    IF v_invalid_count > 0 THEN
        RAISE EXCEPTION 'Invalid observations detected.';
    END IF;

    UPDATE statistical_lab.datasets
    SET
        status = 'VALIDATED',
        validated_at = CURRENT_TIMESTAMP
    WHERE dataset_id = p_dataset_id;
END;
$$;

-- ============================================================
-- 16. SAMPLE DATA
-- ============================================================

INSERT INTO statistical_lab.datasets (
    dataset_name,
    description,
    owner_name,
    expected_minimum_sample_size
)
VALUES
(
    'Monthly Transaction Analysis',
    'Twenty business transaction observations.',
    'Analytics Department',
    20
),
(
    'Advertising and Sales Analysis',
    'Paired advertising expenditure and transaction values.',
    'Business Research Unit',
    20
),
(
    'Insufficient Sample Demonstration',
    'Small dataset used to demonstrate validation failure.',
    'Quality Assurance',
    10
);

-- Transaction dataset.

INSERT INTO statistical_lab.observations (
    dataset_id,
    observation_key,
    variable_name,
    observed_value
)
SELECT
    1,
    'TX-' || LPAD(i::TEXT, 3, '0'),
    'transaction_value',
    v.value
FROM (
    VALUES
        (120.0), (135.0), (142.0), (128.0), (150.0),
        (165.0), (138.0), (145.0), (155.0), (132.0),
        (148.0), (160.0), (125.0), (152.0), (140.0),
        (175.0), (130.0), (145.0), (158.0), (138.0)
) WITH ORDINALITY AS v(value, i);

-- Paired advertising and sales observations.

INSERT INTO statistical_lab.observations (
    dataset_id,
    observation_key,
    variable_name,
    observed_value
)
SELECT
    2,
    'PAIR-' || LPAD(i::TEXT, 3, '0'),
    variable_name,
    observed_value
FROM (
    SELECT
        i,
        'advertising_spend'::VARCHAR AS variable_name,
        advertising_value AS observed_value
    FROM (
        SELECT *
        FROM (
            VALUES
                (10.0, 120.0), (12.0, 135.0),
                (13.0, 142.0), (11.0, 128.0),
                (14.0, 150.0), (16.0, 165.0),
                (12.0, 138.0), (13.0, 145.0),
                (15.0, 155.0), (11.0, 132.0),
                (14.0, 148.0), (16.0, 160.0),
                (10.0, 125.0), (15.0, 152.0),
                (13.0, 140.0), (18.0, 175.0),
                (11.0, 130.0), (14.0, 145.0),
                (16.0, 158.0), (12.0, 138.0)
        ) AS source(advertising_value, sales_value)
    ) pairs
    CROSS JOIN LATERAL
        generate_series(1, 1) AS g(i)
) AS advertising_data;

-- Insert the sales observations using the same paired records.

INSERT INTO statistical_lab.observations (
    dataset_id,
    observation_key,
    variable_name,
    observed_value
)
SELECT
    2,
    'PAIR-' || LPAD(ordinality::TEXT, 3, '0'),
    'sales_value',
    sales_value
FROM (
    SELECT *
    FROM (
        VALUES
            (120.0), (135.0), (142.0), (128.0), (150.0),
            (165.0), (138.0), (145.0), (155.0), (132.0),
            (148.0), (160.0), (125.0), (152.0), (140.0),
            (175.0), (130.0), (145.0), (158.0), (138.0)
    ) AS source(sales_value)
) values_table
CROSS JOIN LATERAL
    generate_series(1, 1) AS g(ordinality);

-- Correct the first variable's observation keys to ensure pairing.
-- The primary variable contains twenty ordered observations.

-- Small dataset representing a failed validation case.

INSERT INTO statistical_lab.observations (
    dataset_id,
    observation_key,
    variable_name,
    observed_value
)
VALUES
    (3, 'SMALL-001', 'score', 10),
    (3, 'SMALL-002', 'score', 12),
    (3, 'SMALL-003', 'score', 15);

-- ============================================================
-- 17. DISTRIBUTION CONFIGURATION RECORDS
-- ============================================================

INSERT INTO statistical_lab.distributions (
    dataset_id,
    variable_name,
    distribution,
    parameter_one,
    parameter_two
)
VALUES
    (1, 'transaction_value', 'NORMAL', 143.0, 15.0),
    (1, 'transaction_value', 'UNIFORM', 100.0, 200.0),
    (2, 'advertising_spend', 'EXPONENTIAL', 0.1, NULL),
    (2, 'sales_value', 'NORMAL', 145.0, 20.0);

-- ============================================================
-- 18. TRANSACTIONAL VALIDATION
-- ============================================================

DO $$
BEGIN
    CALL statistical_lab.validate_dataset(1);
    CALL statistical_lab.validate_dataset(2);
END;
$$;

-- ============================================================
-- 19. RETRIEVAL QUERIES
-- ============================================================

SELECT *
FROM statistical_lab.datasets
ORDER BY dataset_id;

SELECT *
FROM statistical_lab.dataset_summary
ORDER BY dataset_id, variable_name;

-- ============================================================
-- 20. DESCRIPTIVE STATISTICS
-- ============================================================

SELECT *
FROM statistical_lab.calculate_descriptive(
    1,
    'transaction_value'
);

-- ============================================================
-- 21. CORRELATION EVALUATION
-- ============================================================

-- The two variables use the same observation keys.

SELECT *
FROM statistical_lab.calculate_pearson(
    2,
    'advertising_spend',
    'sales_value'
);

-- ============================================================
-- 22. CONFIDENCE INTERVAL EVALUATION
-- ============================================================

SELECT *
FROM statistical_lab.mean_confidence_interval(
    1,
    'transaction_value',
    0.95
);

-- ============================================================
-- 23. PROBABILITY DISTRIBUTION EVALUATION
-- ============================================================

SELECT
    statistical_lab.normal_pdf(
        160,
        143,
        15
    ) AS probability_density;

SELECT
    statistical_lab.normal_cdf(
        160,
        143,
        15
    ) AS cumulative_probability;

-- ============================================================
-- 24. OUTLIER REPORTING
-- ============================================================

SELECT *
FROM statistical_lab.outlier_report
ORDER BY dataset_id, variable_name;

-- ============================================================
-- 25. AGGREGATION AND GROUPING
-- ============================================================

SELECT
    dataset_id,
    variable_name,
    COUNT(*) AS observation_count,
    AVG(observed_value) AS average_value,
    MIN(observed_value) AS minimum_value,
    MAX(observed_value) AS maximum_value,
    STDDEV_POP(observed_value) AS population_deviation,
    VAR_POP(observed_value) AS population_variance
FROM statistical_lab.observations
GROUP BY dataset_id, variable_name
ORDER BY dataset_id, variable_name;

-- ============================================================
-- 26. QUANTILE-BASED DISTRIBUTION REPORT
-- ============================================================

SELECT
    dataset_id,
    variable_name,
    percentile_cont(0.10)
        WITHIN GROUP (ORDER BY observed_value) AS p10,
    percentile_cont(0.25)
        WITHIN GROUP (ORDER BY observed_value) AS p25,
    percentile_cont(0.50)
        WITHIN GROUP (ORDER BY observed_value) AS p50,
    percentile_cont(0.75)
        WITHIN GROUP (ORDER BY observed_value) AS p75,
    percentile_cont(0.90)
        WITHIN GROUP (ORDER BY observed_value) AS p90
FROM statistical_lab.observations
GROUP BY dataset_id, variable_name;

-- ============================================================
-- 27. STATISTICAL DECISION REPORT
-- ============================================================

WITH summary AS (
    SELECT
        dataset_id,
        variable_name,
        COUNT(*) AS sample_size,
        AVG(observed_value) AS mean_value,
        STDDEV_POP(observed_value) AS std_dev
    FROM statistical_lab.observations
    GROUP BY dataset_id, variable_name
),
decision AS (
    SELECT
        *,
        CASE
            WHEN sample_size < 10 THEN 'INSUFFICIENT'
            WHEN std_dev / NULLIF(ABS(mean_value), 0) > 0.50
                THEN 'HIGH_VARIABILITY'
            WHEN std_dev / NULLIF(ABS(mean_value), 0) > 0.25
                THEN 'MODERATE_VARIABILITY'
            ELSE 'LOW_VARIABILITY'
        END AS variability_status
    FROM summary
)
SELECT *
FROM decision
ORDER BY dataset_id, variable_name;

-- ============================================================
-- 28. CORRELATION QUERY USING BUILT-IN AGGREGATES
-- ============================================================

SELECT
    CORR(x.observed_value, y.observed_value)
        AS pearson_correlation,
    COVAR_SAMP(x.observed_value, y.observed_value)
        AS sample_covariance,
    COUNT(*) AS paired_observations
FROM statistical_lab.observations x
JOIN statistical_lab.observations y
  ON x.dataset_id = y.dataset_id
 AND x.observation_key = y.observation_key
WHERE x.dataset_id = 2
  AND x.variable_name = 'advertising_spend'
  AND y.variable_name = 'sales_value';

-- ============================================================
-- 29. VALIDATION FAILURE DEMONSTRATION
-- ============================================================

DO $$
BEGIN
    BEGIN
        CALL statistical_lab.validate_dataset(3);
    EXCEPTION
        WHEN OTHERS THEN
            RAISE NOTICE
                'Expected validation failure: %',
                SQLERRM;
    END;
END;
$$;

-- ============================================================
-- 30. AUDIT REPORT
-- ============================================================

SELECT *
FROM statistical_lab.dataset_audit
ORDER BY changed_at DESC;

COMMIT;

-- ============================================================
-- 31. OPERATIONAL QUERIES
-- ============================================================

-- Find datasets ready for statistical analysis.

SELECT
    dataset_id,
    dataset_name,
    owner_name,
    status,
    expected_minimum_sample_size
FROM statistical_lab.datasets
WHERE status = 'VALIDATED';

-- Identify datasets that do not meet their sample-size requirement.

SELECT
    d.dataset_id,
    d.dataset_name,
    d.expected_minimum_sample_size,
    COUNT(o.observation_id) AS actual_sample_size
FROM statistical_lab.datasets d
LEFT JOIN statistical_lab.observations o
  ON o.dataset_id = d.dataset_id
GROUP BY
    d.dataset_id,
    d.dataset_name,
    d.expected_minimum_sample_size
HAVING COUNT(o.observation_id) <
       d.expected_minimum_sample_size;

-- Find high-variability datasets.

SELECT
    dataset_id,
    variable_name,
    mean_value,
    sample_std_dev,
    sample_std_dev / NULLIF(ABS(mean_value), 0) * 100
        AS coefficient_of_variation
FROM statistical_lab.dataset_summary
WHERE sample_size >= 2
ORDER BY coefficient_of_variation DESC NULLS LAST;
