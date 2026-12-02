/*
 * PRODUCT POSITIONING AND COMPETITIVE INTELLIGENCE DATABASE
 *
 * PostgreSQL 14+
 *
 * Models:
 * - Products and companies
 * - Customer segments and customer needs
 * - Competitive market research
 * - Product attributes and differentiation
 * - Value propositions
 * - Evidence verification
 * - Positioning strategies
 * - Competitive evaluation
 * - Market reporting
 *
 * Run the complete script in a PostgreSQL database.
 */

BEGIN;

CREATE SCHEMA IF NOT EXISTS positioning;

SET search_path TO positioning, public;

-- ============================================================
-- 1. DOMAIN TYPES
-- ============================================================

CREATE TYPE positioning.market_position AS ENUM (
    'leader',
    'challenger',
    'follower',
    'niche'
);

CREATE TYPE positioning.positioning_strategy AS ENUM (
    'cost_leadership',
    'differentiation',
    'focus',
    'premium',
    'balanced'
);

CREATE TYPE positioning.evidence_status AS ENUM (
    'submitted',
    'verified',
    'rejected'
);

CREATE TYPE positioning.evaluation_status AS ENUM (
    'completed',
    'insufficient_evidence',
    'blocked'
);

-- ============================================================
-- 2. COMPANIES
-- ============================================================

CREATE TABLE positioning.companies (
    company_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    company_name VARCHAR(200) NOT NULL UNIQUE,
    website VARCHAR(500),
    headquarters_country VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 3. PRODUCTS
-- ============================================================

CREATE TABLE positioning.products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    company_id BIGINT NOT NULL REFERENCES positioning.companies(company_id),
    product_code VARCHAR(50) NOT NULL UNIQUE,
    product_name VARCHAR(200) NOT NULL,
    category VARCHAR(150) NOT NULL,
    description TEXT,
    price NUMERIC(14, 2) NOT NULL CHECK (price > 0),
    quality_score NUMERIC(4, 2) NOT NULL
        CHECK (quality_score BETWEEN 0 AND 10),
    innovation_score NUMERIC(4, 2) NOT NULL
        CHECK (innovation_score BETWEEN 0 AND 10),
    reliability_score NUMERIC(4, 2) NOT NULL
        CHECK (reliability_score BETWEEN 0 AND 10),
    customer_support_score NUMERIC(4, 2) NOT NULL
        CHECK (customer_support_score BETWEEN 0 AND 10),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (company_id, product_name)
);

CREATE INDEX idx_products_category
ON positioning.products(category)
WHERE active = TRUE;

CREATE INDEX idx_products_company
ON positioning.products(company_id);

CREATE INDEX idx_products_price
ON positioning.products(category, price);

-- ============================================================
-- 4. PRODUCT FEATURES
-- ============================================================

CREATE TABLE positioning.product_features (
    feature_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id) ON DELETE CASCADE,
    feature_name VARCHAR(150) NOT NULL,
    feature_description TEXT,
    UNIQUE (product_id, feature_name)
);

CREATE INDEX idx_product_features_name
ON positioning.product_features(feature_name);

-- ============================================================
-- 5. CUSTOMER SEGMENTS
-- ============================================================

CREATE TABLE positioning.customer_segments (
    segment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    segment_name VARCHAR(150) NOT NULL UNIQUE,
    description TEXT,
    price_sensitivity NUMERIC(4, 2) NOT NULL
        CHECK (price_sensitivity BETWEEN 0 AND 10),
    quality_importance NUMERIC(4, 2) NOT NULL
        CHECK (quality_importance BETWEEN 0 AND 10),
    innovation_importance NUMERIC(4, 2) NOT NULL
        CHECK (innovation_importance BETWEEN 0 AND 10),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (
        price_sensitivity +
        quality_importance +
        innovation_importance > 0
    )
);

CREATE TABLE positioning.customer_needs (
    need_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    segment_id BIGINT NOT NULL
        REFERENCES positioning.customer_segments(segment_id)
        ON DELETE CASCADE,
    need_name VARCHAR(200) NOT NULL,
    importance NUMERIC(4, 2) NOT NULL
        CHECK (importance BETWEEN 0 AND 10),
    UNIQUE (segment_id, need_name)
);

-- ============================================================
-- 6. POSITIONING POLICIES
-- ============================================================

CREATE TABLE positioning.positioning_policies (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    policy_name VARCHAR(150) NOT NULL UNIQUE,
    price_weight NUMERIC(8, 4) NOT NULL DEFAULT 1
        CHECK (price_weight >= 0),
    quality_weight NUMERIC(8, 4) NOT NULL DEFAULT 1
        CHECK (quality_weight >= 0),
    innovation_weight NUMERIC(8, 4) NOT NULL DEFAULT 1
        CHECK (innovation_weight >= 0),
    reliability_weight NUMERIC(8, 4) NOT NULL DEFAULT 1
        CHECK (reliability_weight >= 0),
    support_weight NUMERIC(8, 4) NOT NULL DEFAULT 1
        CHECK (support_weight >= 0),
    differentiation_threshold NUMERIC(5, 2) NOT NULL DEFAULT 1.5
        CHECK (differentiation_threshold >= 0),
    minimum_verified_evidence INTEGER NOT NULL DEFAULT 1
        CHECK (minimum_verified_evidence >= 1),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    CHECK (
        price_weight +
        quality_weight +
        innovation_weight +
        reliability_weight +
        support_weight > 0
    )
);

-- ============================================================
-- 7. COMPETITIVE RELATIONSHIPS
-- ============================================================

CREATE TABLE positioning.competitor_relationships (
    relationship_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id),
    competitor_product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id),
    relationship_type VARCHAR(50) NOT NULL DEFAULT 'direct',
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (product_id <> competitor_product_id),
    UNIQUE (product_id, competitor_product_id)
);

CREATE INDEX idx_competitor_relationships_target
ON positioning.competitor_relationships(product_id);

-- ============================================================
-- 8. COMPETITIVE EVIDENCE
-- ============================================================

CREATE TABLE positioning.competitive_evidence (
    evidence_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id),
    evidence_type VARCHAR(100) NOT NULL,
    description TEXT NOT NULL,
    source_reference TEXT,
    status positioning.evidence_status NOT NULL DEFAULT 'submitted',
    submitted_by VARCHAR(150) NOT NULL,
    verified_by VARCHAR(150),
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    verified_at TIMESTAMPTZ,
    CHECK (
        (status = 'verified' AND verified_by IS NOT NULL
         AND verified_at IS NOT NULL)
        OR
        (status <> 'verified')
    )
);

CREATE INDEX idx_evidence_product_status
ON positioning.competitive_evidence(product_id, status);

-- ============================================================
-- 9. VALUE PROPOSITIONS
-- ============================================================

CREATE TABLE positioning.value_propositions (
    proposition_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id),
    segment_id BIGINT NOT NULL
        REFERENCES positioning.customer_segments(segment_id),
    headline VARCHAR(250) NOT NULL,
    target_customer TEXT NOT NULL,
    customer_problem TEXT NOT NULL,
    unique_benefit TEXT NOT NULL,
    supporting_reason TEXT NOT NULL,
    differentiation_claim TEXT NOT NULL,
    validated BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (product_id, segment_id, headline)
);

CREATE INDEX idx_value_propositions_segment
ON positioning.value_propositions(segment_id);

-- ============================================================
-- 10. POSITIONING EVALUATIONS
-- ============================================================

CREATE TABLE positioning.positioning_evaluations (
    evaluation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id),
    segment_id BIGINT NOT NULL
        REFERENCES positioning.customer_segments(segment_id),
    policy_id BIGINT NOT NULL
        REFERENCES positioning.positioning_policies(policy_id),
    evaluation_status positioning.evaluation_status NOT NULL,
    weighted_score NUMERIC(6, 3)
        CHECK (weighted_score BETWEEN 0 AND 10),
    competitor_average NUMERIC(6, 3)
        CHECK (competitor_average BETWEEN 0 AND 10),
    market_position positioning.market_position,
    strategy positioning.positioning_strategy,
    evaluation_notes TEXT,
    evaluated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (
        evaluation_status <> 'completed'
        OR (
            weighted_score IS NOT NULL
            AND competitor_average IS NOT NULL
            AND market_position IS NOT NULL
            AND strategy IS NOT NULL
        )
    )
);

CREATE INDEX idx_evaluations_product_date
ON positioning.positioning_evaluations(product_id, evaluated_at DESC);

CREATE INDEX idx_evaluations_segment_score
ON positioning.positioning_evaluations(segment_id, weighted_score DESC);

-- ============================================================
-- 11. COMPETITIVE DIFFERENTIATION
-- ============================================================

CREATE TABLE positioning.differentiation_metrics (
    metric_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    evaluation_id BIGINT NOT NULL
        REFERENCES positioning.positioning_evaluations(evaluation_id)
        ON DELETE CASCADE,
    attribute_name VARCHAR(100) NOT NULL,
    target_score NUMERIC(6, 3) NOT NULL,
    competitor_average NUMERIC(6, 3) NOT NULL,
    difference_score NUMERIC(6, 3) NOT NULL,
    classification VARCHAR(30) NOT NULL
        CHECK (classification IN ('advantage', 'gap', 'parity')),
    UNIQUE (evaluation_id, attribute_name),
    CHECK (
        ABS(difference_score - (target_score - competitor_average)) < 0.002
    )
);

-- ============================================================
-- 12. EVALUATION COMPETITORS
-- ============================================================

CREATE TABLE positioning.evaluation_competitors (
    evaluation_id BIGINT NOT NULL
        REFERENCES positioning.positioning_evaluations(evaluation_id)
        ON DELETE CASCADE,
    competitor_product_id BIGINT NOT NULL
        REFERENCES positioning.products(product_id),
    competitor_score NUMERIC(6, 3) NOT NULL
        CHECK (competitor_score BETWEEN 0 AND 10),
    PRIMARY KEY (evaluation_id, competitor_product_id)
);

-- ============================================================
-- 13. INTEGRITY TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION positioning.validate_competitor_category()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    target_category TEXT;
    competitor_category TEXT;
BEGIN
    SELECT category
    INTO target_category
    FROM positioning.products
    WHERE product_id = NEW.product_id;

    SELECT category
    INTO competitor_category
    FROM positioning.products
    WHERE product_id = NEW.competitor_product_id;

    IF target_category IS NULL OR competitor_category IS NULL THEN
        RAISE EXCEPTION 'Both products must exist.';
    END IF;

    IF target_category <> competitor_category THEN
        RAISE EXCEPTION
            'Competitive products must belong to the same category.';
    END IF;

    IF NEW.product_id = NEW.competitor_product_id THEN
        RAISE EXCEPTION 'A product cannot compete against itself.';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_competitor_category
BEFORE INSERT OR UPDATE
ON positioning.competitor_relationships
FOR EACH ROW
EXECUTE FUNCTION positioning.validate_competitor_category();

-- ============================================================
-- 14. EVIDENCE STATE TRANSITION TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION positioning.validate_evidence_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.status <> NEW.status THEN
        IF OLD.status <> 'submitted' THEN
            RAISE EXCEPTION
                'Only submitted evidence can change verification status.';
        END IF;

        IF NEW.status = 'verified' THEN
            IF NEW.verified_by IS NULL OR NEW.verified_at IS NULL THEN
                RAISE EXCEPTION
                    'Verification requires an identified reviewer and timestamp.';
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_evidence_transition
BEFORE UPDATE
ON positioning.competitive_evidence
FOR EACH ROW
EXECUTE FUNCTION positioning.validate_evidence_transition();

-- ============================================================
-- 15. AUTOMATED ATTRIBUTE COMPARISON FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION positioning.compare_attribute(
    p_target NUMERIC,
    p_competitor NUMERIC,
    p_threshold NUMERIC
)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_target - p_competitor >= p_threshold THEN
        RETURN 'advantage';
    ELSIF p_target - p_competitor <= -p_threshold THEN
        RETURN 'gap';
    END IF;

    RETURN 'parity';
END;
$$;

-- ============================================================
-- 16. POSITIONING EVALUATION PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE positioning.evaluate_product(
    IN p_product_code VARCHAR,
    IN p_segment_name VARCHAR,
    IN p_policy_name VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_product positioning.products%ROWTYPE;
    v_segment positioning.customer_segments%ROWTYPE;
    v_policy positioning.positioning_policies%ROWTYPE;

    v_max_price NUMERIC;
    v_total_weight NUMERIC;
    v_weighted_score NUMERIC;
    v_competitor_average NUMERIC;
    v_highest_competitor NUMERIC;

    v_price_weight NUMERIC;
    v_quality_weight NUMERIC;
    v_innovation_weight NUMERIC;
    v_reliability_weight NUMERIC;
    v_support_weight NUMERIC;

    v_price_score NUMERIC;
    v_target_score NUMERIC;

    v_evaluation_id BIGINT;
    v_competitor_count INTEGER;
    v_evidence_count INTEGER;

    v_position positioning.market_position;
    v_strategy positioning.positioning_strategy;

    v_attribute RECORD;
    v_competitor RECORD;
BEGIN
    SELECT *
    INTO v_product
    FROM positioning.products
    WHERE product_code = p_product_code
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active product not found: %', p_product_code;
    END IF;

    SELECT *
    INTO v_segment
    FROM positioning.customer_segments
    WHERE LOWER(segment_name) = LOWER(p_segment_name)
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active customer segment not found.';
    END IF;

    SELECT *
    INTO v_policy
    FROM positioning.positioning_policies
    WHERE policy_name = p_policy_name
      AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active positioning policy not found.';
    END IF;

    SELECT COUNT(*)
    INTO v_competitor_count
    FROM positioning.competitor_relationships cr
    JOIN positioning.products cp
      ON cp.product_id = cr.competitor_product_id
    WHERE cr.product_id = v_product.product_id
      AND cp.active = TRUE;

    IF v_competitor_count = 0 THEN
        RAISE EXCEPTION 'At least one active competitor is required.';
    END IF;

    SELECT COUNT(*)
    INTO v_evidence_count
    FROM positioning.competitive_evidence
    WHERE product_id = v_product.product_id
      AND status = 'verified';

    IF v_evidence_count < v_policy.minimum_verified_evidence THEN
        INSERT INTO positioning.positioning_evaluations (
            product_id,
            segment_id,
            policy_id,
            evaluation_status,
            evaluation_notes
        )
        VALUES (
            v_product.product_id,
            v_segment.segment_id,
            v_policy.policy_id,
            'insufficient_evidence',
            'Verified evidence threshold not met.'
        );

        RAISE NOTICE
            'Evaluation recorded as insufficient evidence for product %.',
            p_product_code;

        RETURN;
    END IF;

    SELECT MAX(price)
    INTO v_max_price
    FROM (
        SELECT v_product.price AS price

        UNION ALL

        SELECT cp.price
        FROM positioning.competitor_relationships cr
        JOIN positioning.products cp
          ON cp.product_id = cr.competitor_product_id
        WHERE cr.product_id = v_product.product_id
          AND cp.active = TRUE
    ) prices;

    SELECT
        v_policy.price_weight * v_segment.price_sensitivity,
        v_policy.quality_weight * v_segment.quality_importance,
        v_policy.innovation_weight * v_segment.innovation_importance,
        v_policy.reliability_weight * v_segment.quality_importance,
        v_policy.support_weight * v_segment.quality_importance
    INTO
        v_price_weight,
        v_quality_weight,
        v_innovation_weight,
        v_reliability_weight,
        v_support_weight;

    v_total_weight :=
        v_price_weight +
        v_quality_weight +
        v_innovation_weight +
        v_reliability_weight +
        v_support_weight;

    IF v_total_weight <= 0 THEN
        RAISE EXCEPTION 'Invalid customer preference weights.';
    END IF;

    -- A lower normalized price receives a higher affordability score.
    v_price_score :=
        10 * (1 - v_product.price / v_max_price);

    v_target_score := (
        v_price_score * v_price_weight +
        v_product.quality_score * v_quality_weight +
        v_product.innovation_score * v_innovation_weight +
        v_product.reliability_score * v_reliability_weight +
        v_product.customer_support_score * v_support_weight
    ) / v_total_weight;

    WITH competitor_attributes AS (
        SELECT
            10 * (1 - cp.price / v_max_price) AS price_score,
            cp.quality_score,
            cp.innovation_score,
            cp.reliability_score,
            cp.customer_support_score
        FROM positioning.competitor_relationships cr
        JOIN positioning.products cp
          ON cp.product_id = cr.competitor_product_id
        WHERE cr.product_id = v_product.product_id
          AND cp.active = TRUE
    ),
    scored_competitors AS (
        SELECT (
            price_score * v_price_weight +
            quality_score * v_quality_weight +
            innovation_score * v_innovation_weight +
            reliability_score * v_reliability_weight +
            customer_support_score * v_support_weight
        ) / v_total_weight AS score
        FROM competitor_attributes
    )
    SELECT
        AVG(score),
        MAX(score)
    INTO
        v_competitor_average,
        v_highest_competitor
    FROM scored_competitors;

    IF v_target_score >= v_highest_competitor THEN
        v_position := 'leader';
    ELSIF v_target_score > v_competitor_average THEN
        v_position := 'challenger';
    ELSE
        v_position := 'follower';
    END IF;

    -- Strategy selection uses measurable comparative attributes.
    WITH competitor_averages AS (
        SELECT
            AVG(10 * (1 - cp.price / v_max_price)) AS price_score,
            AVG(cp.quality_score) AS quality_score,
            AVG(cp.innovation_score) AS innovation_score
        FROM positioning.competitor_relationships cr
        JOIN positioning.products cp
          ON cp.product_id = cr.competitor_product_id
        WHERE cr.product_id = v_product.product_id
          AND cp.active = TRUE
    )
    SELECT
        CASE
            WHEN v_price_score - ca.price_score >= 2
                THEN 'cost_leadership'::positioning.positioning_strategy
            WHEN v_product.quality_score - ca.quality_score >= 2
                OR v_product.innovation_score - ca.innovation_score >= 2
                THEN 'differentiation'::positioning.positioning_strategy
            WHEN v_target_score >= 8
                THEN 'premium'::positioning.positioning_strategy
            ELSE 'balanced'::positioning.positioning_strategy
        END
    INTO v_strategy
    FROM competitor_averages ca;

    INSERT INTO positioning.positioning_evaluations (
        product_id,
        segment_id,
        policy_id,
        evaluation_status,
        weighted_score,
        competitor_average,
        market_position,
        strategy,
        evaluation_notes
    )
    VALUES (
        v_product.product_id,
        v_segment.segment_id,
        v_policy.policy_id,
        'completed',
        ROUND(v_target_score, 3),
        ROUND(v_competitor_average, 3),
        v_position,
        v_strategy,
        'Evaluation uses customer-weighted normalized product attributes.'
    )
    RETURNING evaluation_id INTO v_evaluation_id;

    -- Store the individual competitor scores for auditability.
    FOR v_competitor IN
        SELECT
            cp.product_id,
            (
                (
                    10 * (1 - cp.price / v_max_price) * v_price_weight +
                    cp.quality_score * v_quality_weight +
                    cp.innovation_score * v_innovation_weight +
                    cp.reliability_score * v_reliability_weight +
                    cp.customer_support_score * v_support_weight
                ) / v_total_weight
            ) AS score
        FROM positioning.competitor_relationships cr
        JOIN positioning.products cp
          ON cp.product_id = cr.competitor_product_id
        WHERE cr.product_id = v_product.product_id
          AND cp.active = TRUE
    LOOP
        INSERT INTO positioning.evaluation_competitors (
            evaluation_id,
            competitor_product_id,
            competitor_score
        )
        VALUES (
            v_evaluation_id,
            v_competitor.product_id,
            ROUND(v_competitor.score, 3)
        );
    END LOOP;

    -- Persist five independent differentiation dimensions.
    FOR v_attribute IN
        SELECT *
        FROM (
            VALUES
                (
                    'price',
                    v_price_score,
                    (
                        SELECT AVG(10 * (1 - cp.price / v_max_price))
                        FROM positioning.competitor_relationships cr
                        JOIN positioning.products cp
                          ON cp.product_id = cr.competitor_product_id
                        WHERE cr.product_id = v_product.product_id
                          AND cp.active = TRUE
                    )
                ),
                (
                    'quality',
                    v_product.quality_score,
                    (
                        SELECT AVG(cp.quality_score)
                        FROM positioning.competitor_relationships cr
                        JOIN positioning.products cp
                          ON cp.product_id = cr.competitor_product_id
                        WHERE cr.product_id = v_product.product_id
                          AND cp.active = TRUE
                    )
                ),
                (
                    'innovation',
                    v_product.innovation_score,
                    (
                        SELECT AVG(cp.innovation_score)
                        FROM positioning.competitor_relationships cr
                        JOIN positioning.products cp
                          ON cp.product_id = cr.competitor_product_id
                        WHERE cr.product_id = v_product.product_id
                          AND cp.active = TRUE
                    )
                ),
                (
                    'reliability',
                    v_product.reliability_score,
                    (
                        SELECT AVG(cp.reliability_score)
                        FROM positioning.competitor_relationships cr
                        JOIN positioning.products cp
                          ON cp.product_id = cr.competitor_product_id
                        WHERE cr.product_id = v_product.product_id
                          AND cp.active = TRUE
                    )
                ),
                (
                    'customer_support',
                    v_product.customer_support_score,
                    (
                        SELECT AVG(cp.customer_support_score)
                        FROM positioning.competitor_relationships cr
                        JOIN positioning.products cp
                          ON cp.product_id = cr.competitor_product_id
                        WHERE cr.product_id = v_product.product_id
                          AND cp.active = TRUE
                    )
                )
        ) AS attributes(attribute_name, target_score, competitor_average)
    LOOP
        INSERT INTO positioning.differentiation_metrics (
            evaluation_id,
            attribute_name,
            target_score,
            competitor_average,
            difference_score,
            classification
        )
        VALUES (
            v_evaluation_id,
            v_attribute.attribute_name,
            v_attribute.target_score,
            v_attribute.competitor_average,
            v_attribute.target_score - v_attribute.competitor_average,
            positioning.compare_attribute(
                v_attribute.target_score,
                v_attribute.competitor_average,
                v_policy.differentiation_threshold
            )
        );
    END LOOP;

    RAISE NOTICE
        'Evaluation % completed with score %.',
        v_evaluation_id,
        ROUND(v_target_score, 3);
END;
$$;

-- ============================================================
-- 17. REPORTING VIEWS
-- ============================================================

CREATE OR REPLACE VIEW positioning.latest_positioning_report AS
SELECT DISTINCT ON (e.product_id, e.segment_id)
    e.evaluation_id,
    p.product_code,
    p.product_name,
    c.company_name,
    p.category,
    s.segment_name,
    e.weighted_score,
    e.competitor_average,
    e.market_position,
    e.strategy,
    e.evaluation_status,
    e.evaluated_at
FROM positioning.positioning_evaluations e
JOIN positioning.products p
    ON p.product_id = e.product_id
JOIN positioning.companies c
    ON c.company_id = p.company_id
JOIN positioning.customer_segments s
    ON s.segment_id = e.segment_id
ORDER BY
    e.product_id,
    e.segment_id,
    e.evaluated_at DESC,
    e.evaluation_id DESC;

CREATE OR REPLACE VIEW positioning.differentiation_report AS
SELECT
    p.product_code,
    p.product_name,
    s.segment_name,
    e.evaluation_id,
    d.attribute_name,
    d.target_score,
    d.competitor_average,
    d.difference_score,
    d.classification
FROM positioning.differentiation_metrics d
JOIN positioning.positioning_evaluations e
    ON e.evaluation_id = d.evaluation_id
JOIN positioning.products p
    ON p.product_id = e.product_id
JOIN positioning.customer_segments s
    ON s.segment_id = e.segment_id;

CREATE OR REPLACE VIEW positioning.verified_evidence_summary AS
SELECT
    p.product_code,
    p.product_name,
    COUNT(e.evidence_id) FILTER (
        WHERE e.status = 'verified'
    ) AS verified_evidence_count,
    COUNT(e.evidence_id) FILTER (
        WHERE e.status = 'submitted'
    ) AS pending_evidence_count,
    COUNT(e.evidence_id) FILTER (
        WHERE e.status = 'rejected'
    ) AS rejected_evidence_count
FROM positioning.products p
LEFT JOIN positioning.competitive_evidence e
    ON e.product_id = p.product_id
GROUP BY p.product_id, p.product_code, p.product_name;

-- ============================================================
-- 18. SAMPLE COMPANY DATA
-- ============================================================

INSERT INTO positioning.companies (
    company_name,
    website,
    headquarters_country
)
VALUES
(
    'Nexus Systems',
    'https://example.com/nexus',
    'India'
),
(
    'Core Technologies',
    'https://example.com/core',
    'United States'
),
(
    'Velocity Labs',
    'https://example.com/velocity',
    'Germany'
);

-- ============================================================
-- 19. SAMPLE PRODUCTS
-- ============================================================

INSERT INTO positioning.products (
    company_id,
    product_code,
    product_name,
    category,
    description,
    price,
    quality_score,
    innovation_score,
    reliability_score,
    customer_support_score
)
SELECT
    c.company_id,
    v.product_code,
    v.product_name,
    'Enterprise Software',
    v.description,
    v.price,
    v.quality_score,
    v.innovation_score,
    v.reliability_score,
    v.customer_support_score
FROM (
    VALUES
    (
        'Nexus Systems',
        'P001',
        'Nexus Enterprise',
        'Enterprise security and automation platform',
        1200::NUMERIC,
        9.2::NUMERIC,
        9.0::NUMERIC,
        9.5::NUMERIC,
        9.0::NUMERIC
    ),
    (
        'Core Technologies',
        'P002',
        'Core Business Suite',
        'Business reporting and analytics platform',
        950::NUMERIC,
        8.0::NUMERIC,
        7.0::NUMERIC,
        8.2::NUMERIC,
        7.5::NUMERIC
    ),
    (
        'Velocity Labs',
        'P003',
        'Velocity Platform',
        'Advanced enterprise automation platform',
        1500::NUMERIC,
        8.7::NUMERIC,
        9.5::NUMERIC,
        8.5::NUMERIC,
        8.0::NUMERIC
    )
) AS v(
    company_name,
    product_code,
    product_name,
    description,
    price,
    quality_score,
    innovation_score,
    reliability_score,
    customer_support_score
)
JOIN positioning.companies c
    ON c.company_name = v.company_name;

-- ============================================================
-- 20. SAMPLE PRODUCT FEATURES
-- ============================================================

INSERT INTO positioning.product_features (
    product_id,
    feature_name,
    feature_description
)
SELECT
    p.product_id,
    v.feature_name,
    v.description
FROM (
    VALUES
    ('P001', 'Advanced Security', 'Enterprise security controls'),
    ('P001', 'Automation', 'Automated operational workflows'),
    ('P001', 'Analytics', 'Business intelligence and analytics'),
    ('P002', 'Analytics', 'Business reporting and analytics'),
    ('P002', 'Reporting', 'Operational reporting'),
    ('P003', 'Automation', 'Advanced process automation'),
    ('P003', 'Integration', 'Enterprise application integration'),
    ('P003', 'Advanced Security', 'Security-focused architecture')
) AS v(product_code, feature_name, description)
JOIN positioning.products p
    ON p.product_code = v.product_code;

-- ============================================================
-- 21. SAMPLE CUSTOMER SEGMENTS
-- ============================================================

INSERT INTO positioning.customer_segments (
    segment_name,
    description,
    price_sensitivity,
    quality_importance,
    innovation_importance
)
VALUES
(
    'Enterprise Technology Buyers',
    'Organizations requiring secure and reliable enterprise systems.',
    4,
    9,
    8
),
(
    'Budget-Conscious Organizations',
    'Organizations prioritizing affordability and essential capabilities.',
    9,
    6,
    3
);

INSERT INTO positioning.customer_needs (
    segment_id,
    need_name,
    importance
)
SELECT
    s.segment_id,
    v.need_name,
    v.importance
FROM (
    VALUES
    ('Enterprise Technology Buyers', 'Security', 10::NUMERIC),
    ('Enterprise Technology Buyers', 'Reliability', 9::NUMERIC),
    ('Enterprise Technology Buyers', 'Scalability', 9::NUMERIC),
    ('Enterprise Technology Buyers', 'Technical Support', 8::NUMERIC),
    ('Budget-Conscious Organizations', 'Affordability', 10::NUMERIC),
    ('Budget-Conscious Organizations', 'Basic Reliability', 7::NUMERIC)
) AS v(segment_name, need_name, importance)
JOIN positioning.customer_segments s
    ON s.segment_name = v.segment_name;

-- ============================================================
-- 22. POSITIONING POLICIES
-- ============================================================

INSERT INTO positioning.positioning_policies (
    policy_name,
    price_weight,
    quality_weight,
    innovation_weight,
    reliability_weight,
    support_weight,
    differentiation_threshold,
    minimum_verified_evidence
)
VALUES
(
    'Enterprise Standard',
    1,
    1,
    1,
    1,
    0.8,
    1.5,
    1
),
(
    'Budget Market Standard',
    1.5,
    0.8,
    0.6,
    0.8,
    0.5,
    1.0,
    1
);

-- ============================================================
-- 23. COMPETITIVE RELATIONSHIPS
-- ============================================================

INSERT INTO positioning.competitor_relationships (
    product_id,
    competitor_product_id,
    relationship_type
)
SELECT
    target.product_id,
    competitor.product_id,
    'direct'
FROM positioning.products target
JOIN positioning.products competitor
    ON competitor.category = target.category
   AND competitor.product_id <> target.product_id
WHERE target.product_code IN ('P001', 'P002', 'P003');

-- ============================================================
-- 24. EVIDENCE RECORDS
-- ============================================================

INSERT INTO positioning.competitive_evidence (
    product_id,
    evidence_type,
    description,
    source_reference,
    status,
    submitted_by,
    verified_by,
    verified_at
)
SELECT
    p.product_id,
    'customer_validation',
    'Documented enterprise customer satisfaction assessment.',
    'Internal customer research record',
    'verified',
    'research_analyst',
    'research_manager',
    CURRENT_TIMESTAMP
FROM positioning.products p
WHERE p.product_code = 'P001';

INSERT INTO positioning.competitive_evidence (
    product_id,
    evidence_type,
    description,
    source_reference,
    status,
    submitted_by
)
SELECT
    p.product_id,
    'feature_assessment',
    'Submitted feature comparison awaiting independent validation.',
    'Product assessment record',
    'submitted',
    'product_analyst'
FROM positioning.products p
WHERE p.product_code = 'P002';

INSERT INTO positioning.competitive_evidence (
    product_id,
    evidence_type,
    description,
    source_reference,
    status,
    submitted_by,
    verified_by,
    verified_at
)
SELECT
    p.product_id,
    'reliability_assessment',
    'Verified operational reliability assessment.',
    'Quality assurance assessment',
    'verified',
    'quality_analyst',
    'quality_manager',
    CURRENT_TIMESTAMP
FROM positioning.products p
WHERE p.product_code = 'P003';

-- ============================================================
-- 25. VALUE PROPOSITION RECORDS
-- ============================================================

INSERT INTO positioning.value_propositions (
    product_id,
    segment_id,
    headline,
    target_customer,
    customer_problem,
    unique_benefit,
    supporting_reason,
    differentiation_claim,
    validated
)
SELECT
    p.product_id,
    s.segment_id,
    'Reliable enterprise operations',
    'Enterprise technology decision-makers',
    'Operational complexity and reliability requirements',
    'Integrated security, automation and reliability capabilities',
    'Documented product attributes and verified customer evidence',
    'Differentiation must be supported by comparative evidence.',
    TRUE
FROM positioning.products p
JOIN positioning.customer_segments s
    ON s.segment_name = 'Enterprise Technology Buyers'
WHERE p.product_code = 'P001';

-- ============================================================
-- 26. EXECUTE POSITIONING WORKFLOWS
-- ============================================================

-- Each procedure call runs inside the current transaction.
CALL positioning.evaluate_product(
    'P001',
    'Enterprise Technology Buyers',
    'Enterprise Standard'
);

CALL positioning.evaluate_product(
    'P002',
    'Enterprise Technology Buyers',
    'Enterprise Standard'
);

CALL positioning.evaluate_product(
    'P003',
    'Enterprise Technology Buyers',
    'Enterprise Standard'
);

-- P002 has submitted but unverified evidence. Its evaluation
-- is recorded as insufficient evidence.

-- ============================================================
-- 27. RETRIEVAL QUERY
-- ============================================================

SELECT
    product_code,
    product_name,
    company_name,
    category,
    weighted_score,
    market_position,
    strategy,
    evaluation_status
FROM positioning.latest_positioning_report
ORDER BY weighted_score DESC NULLS LAST;

-- ============================================================
-- 28. VALIDATION QUERY
-- ============================================================

SELECT
    p.product_code,
    p.product_name,
    COUNT(e.evidence_id) FILTER (
        WHERE e.status = 'verified'
    ) AS verified_evidence,
    pol.minimum_verified_evidence,
    (
        COUNT(e.evidence_id) FILTER (
            WHERE e.status = 'verified'
        ) >= pol.minimum_verified_evidence
    ) AS eligible_for_evaluation
FROM positioning.products p
CROSS JOIN positioning.positioning_policies pol
LEFT JOIN positioning.competitive_evidence e
    ON e.product_id = p.product_id
WHERE pol.policy_name = 'Enterprise Standard'
GROUP BY
    p.product_id,
    p.product_code,
    p.product_name,
    pol.minimum_verified_evidence
ORDER BY p.product_code;

-- ============================================================
-- 29. AGGREGATION QUERY
-- ============================================================

SELECT
    segment_name,
    COUNT(*) FILTER (
        WHERE evaluation_status = 'completed'
    ) AS completed_evaluations,
    COUNT(*) FILTER (
        WHERE evaluation_status = 'insufficient_evidence'
    ) AS insufficient_evaluations,
    ROUND(AVG(weighted_score), 2) AS average_positioning_score,
    MAX(weighted_score) AS highest_score,
    MIN(weighted_score) AS lowest_score
FROM positioning.latest_positioning_report
GROUP BY segment_name;

-- ============================================================
-- 30. DIFFERENTIATION REPORT
-- ============================================================

SELECT
    product_code,
    product_name,
    segment_name,
    attribute_name,
    target_score,
    competitor_average,
    difference_score,
    classification
FROM positioning.differentiation_report
ORDER BY
    product_code,
    difference_score DESC;

-- ============================================================
-- 31. STRATEGY DISTRIBUTION
-- ============================================================

SELECT
    strategy,
    market_position,
    COUNT(*) AS product_count,
    ROUND(AVG(weighted_score), 2) AS average_score
FROM positioning.latest_positioning_report
WHERE evaluation_status = 'completed'
GROUP BY strategy, market_position
ORDER BY product_count DESC;

-- ============================================================
-- 32. EVIDENCE AUDIT
-- ============================================================

SELECT
    product_code,
    product_name,
    verified_evidence_count,
    pending_evidence_count,
    rejected_evidence_count
FROM positioning.verified_evidence_summary
ORDER BY product_code;

-- ============================================================
-- 33. CTE-BASED COMPETITIVE ANALYSIS
-- ============================================================

WITH ranked_products AS (
    SELECT
        product_code,
        product_name,
        segment_name,
        weighted_score,
        market_position,
        strategy,
        DENSE_RANK() OVER (
            PARTITION BY segment_name
            ORDER BY weighted_score DESC
        ) AS competitive_rank
    FROM positioning.latest_positioning_report
    WHERE evaluation_status = 'completed'
),
positioning_gaps AS (
    SELECT
        product_code,
        COUNT(*) FILTER (
            WHERE classification = 'gap'
        ) AS gap_count,
        COUNT(*) FILTER (
            WHERE classification = 'advantage'
        ) AS advantage_count
    FROM positioning.differentiation_report
    GROUP BY product_code
)
SELECT
    r.product_code,
    r.product_name,
    r.segment_name,
    r.weighted_score,
    r.competitive_rank,
    g.advantage_count,
    g.gap_count
FROM ranked_products r
JOIN positioning_gaps g
    ON g.product_code = r.product_code
ORDER BY r.competitive_rank;

-- ============================================================
-- 34. EXAMPLE TRANSACTION HANDLING
-- ============================================================

-- Demonstrates atomic evidence submission and verification.
-- The example is rolled back to avoid changing the initial dataset.

SAVEPOINT evidence_test;

INSERT INTO positioning.competitive_evidence (
    product_id,
    evidence_type,
    description,
    source_reference,
    status,
    submitted_by
)
SELECT
    product_id,
    'market_research',
    'Temporary market research record for transaction testing.',
    'Transaction test',
    'submitted',
    'transaction_test'
FROM positioning.products
WHERE product_code = 'P001';

UPDATE positioning.competitive_evidence
SET
    status = 'verified',
    verified_by = 'audit_manager',
    verified_at = CURRENT_TIMESTAMP
WHERE evidence_type = 'market_research'
  AND submitted_by = 'transaction_test'
  AND status = 'submitted';

ROLLBACK TO SAVEPOINT evidence_test;

-- ============================================================
-- 35. DATA INTEGRITY TEST
-- ============================================================

DO $$
DECLARE
    v_count INTEGER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM positioning.products;

    IF v_count < 3 THEN
        RAISE EXCEPTION 'Sample product dataset is incomplete.';
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM positioning.competitor_relationships;

    IF v_count < 2 THEN
        RAISE EXCEPTION 'Competitive relationships are incomplete.';
    END IF;

    RAISE NOTICE 'Product positioning integrity checks passed.';
END;
$$;

COMMIT;
