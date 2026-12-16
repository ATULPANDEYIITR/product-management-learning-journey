/*
 Responsible AI Product Management
 PostgreSQL implementation.

 Evaluates:
 1. Bias
 2. Fairness
 3. Explainability
 4. Privacy
 5. Safety
 6. Governance
*/

CREATE TABLE IF NOT EXISTS responsible_ai_assessments (
    assessment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    product_name VARCHAR(200) NOT NULL,

    bias_score NUMERIC(5,2) NOT NULL,
    fairness_score NUMERIC(5,2) NOT NULL,
    explainability_score NUMERIC(5,2) NOT NULL,
    privacy_score NUMERIC(5,2) NOT NULL,
    safety_score NUMERIC(5,2) NOT NULL,
    governance_score NUMERIC(5,2) NOT NULL,

    bias_evidence BOOLEAN NOT NULL,
    fairness_evidence BOOLEAN NOT NULL,
    explainability_evidence BOOLEAN NOT NULL,
    privacy_evidence BOOLEAN NOT NULL,
    safety_evidence BOOLEAN NOT NULL,
    governance_evidence BOOLEAN NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_product_name
        CHECK (length(trim(product_name)) > 0),

    CONSTRAINT valid_bias_score
        CHECK (bias_score BETWEEN 0 AND 100),

    CONSTRAINT valid_fairness_score
        CHECK (fairness_score BETWEEN 0 AND 100),

    CONSTRAINT valid_explainability_score
        CHECK (explainability_score BETWEEN 0 AND 100),

    CONSTRAINT valid_privacy_score
        CHECK (privacy_score BETWEEN 0 AND 100),

    CONSTRAINT valid_safety_score
        CHECK (safety_score BETWEEN 0 AND 100),

    CONSTRAINT valid_governance_score
        CHECK (governance_score BETWEEN 0 AND 100)
);


CREATE OR REPLACE FUNCTION evaluate_responsible_ai(
    p_assessment_id BIGINT
)
RETURNS TABLE (
    product_name TEXT,
    average_score NUMERIC,
    release_decision TEXT,
    missing_evidence TEXT[],
    weak_dimensions TEXT[],
    critical_dimensions TEXT[]
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    assessment RECORD;
    v_scores NUMERIC[];
    v_names TEXT[] := ARRAY[
        'Bias',
        'Fairness',
        'Explainability',
        'Privacy',
        'Safety',
        'Governance'
    ];
    v_evidence BOOLEAN[];
    v_average NUMERIC;
    v_missing TEXT[] := ARRAY[]::TEXT[];
    v_weak TEXT[] := ARRAY[]::TEXT[];
    v_critical TEXT[] := ARRAY[]::TEXT[];
    v_decision TEXT;
    i INTEGER;
BEGIN

    SELECT *
    INTO assessment
    FROM responsible_ai_assessments
    WHERE assessment_id = p_assessment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Assessment ID % does not exist.',
            p_assessment_id;
    END IF;

    v_scores := ARRAY[
        assessment.bias_score,
        assessment.fairness_score,
        assessment.explainability_score,
        assessment.privacy_score,
        assessment.safety_score,
        assessment.governance_score
    ];

    v_evidence := ARRAY[
        assessment.bias_evidence,
        assessment.fairness_evidence,
        assessment.explainability_evidence,
        assessment.privacy_evidence,
        assessment.safety_evidence,
        assessment.governance_evidence
    ];

    SELECT AVG(value)
    INTO v_average
    FROM unnest(v_scores) AS scores(value);

    FOR i IN 1..6 LOOP

        IF NOT v_evidence[i] THEN
            v_missing := array_append(v_missing, v_names[i]);
        END IF;

        IF v_scores[i] < 70 THEN
            v_weak := array_append(v_weak, v_names[i]);
        END IF;

        IF v_scores[i] < 50 THEN
            v_critical := array_append(v_critical, v_names[i]);
        END IF;

    END LOOP;

    IF cardinality(v_missing) > 0
       OR cardinality(v_critical) > 0 THEN

        v_decision := 'BLOCK';

    ELSIF v_average >= 80
       AND cardinality(v_weak) = 0 THEN

        v_decision := 'APPROVE';

    ELSE

        v_decision := 'CONDITIONAL APPROVAL';

    END IF;

    RETURN QUERY
    SELECT
        assessment.product_name::TEXT,
        ROUND(v_average, 2),
        v_decision,
        v_missing,
        v_weak,
        v_critical;

END;
$$;


-- Example AI product assessment.

INSERT INTO responsible_ai_assessments (
    product_name,

    bias_score,
    fairness_score,
    explainability_score,
    privacy_score,
    safety_score,
    governance_score,

    bias_evidence,
    fairness_evidence,
    explainability_evidence,
    privacy_evidence,
    safety_evidence,
    governance_evidence
)
VALUES (
    'AI Decision Support Platform',

    85,
    88,
    82,
    91,
    89,
    92,

    TRUE,
    TRUE,
    TRUE,
    TRUE,
    TRUE,
    TRUE
)
RETURNING assessment_id;


-- Evaluate the most recently inserted assessment.
-- This statement assumes the example INSERT was executed.

SELECT *
FROM evaluate_responsible_ai(
    (
        SELECT MAX(assessment_id)
        FROM responsible_ai_assessments
    )
);


-- Retrieve assessment history.

SELECT
    assessment_id,
    product_name,
    created_at,
    (
        bias_score +
        fairness_score +
        explainability_score +
        privacy_score +
        safety_score +
        governance_score
    ) / 6.0 AS average_score
FROM responsible_ai_assessments
ORDER BY created_at DESC;


-- Index for product-based assessment retrieval.

CREATE INDEX IF NOT EXISTS
    idx_responsible_ai_product
ON responsible_ai_assessments(product_name);


-- Index for chronological assessment retrieval.

CREATE INDEX IF NOT EXISTS
    idx_responsible_ai_created_at
ON responsible_ai_assessments(created_at DESC);
