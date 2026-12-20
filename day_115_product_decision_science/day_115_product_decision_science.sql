/*
 Day 115: Product Decision Science
 PostgreSQL factor table, demonstration assessment, and decision summary.
*/
CREATE TABLE IF NOT EXISTS pm_day_115_factor_assessments(
 assessment_code TEXT NOT NULL,product_name TEXT NOT NULL,factor_name TEXT NOT NULL,
 weight NUMERIC(8,2) NOT NULL CHECK(weight>0),
 score NUMERIC(5,2) NOT NULL CHECK(score BETWEEN 0 AND 100),
 evidence_available BOOLEAN NOT NULL,
 assessed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 PRIMARY KEY(assessment_code,factor_name),
 CHECK(length(trim(assessment_code))>0),
 CHECK(length(trim(product_name))>0),
 CHECK(length(trim(factor_name))>0)
);
INSERT INTO pm_day_115_factor_assessments(assessment_code,product_name,factor_name,weight,score,evidence_available)
VALUES
 ('DAY115-DEMO','Product Decision Science','Decision framing',15.0,80.0,true),
 ('DAY115-DEMO','Product Decision Science','Alternative design',15.0,72.0,true),
 ('DAY115-DEMO','Product Decision Science','Probability calibration',20.0,68.0,true),
 ('DAY115-DEMO','Product Decision Science','Expected-value analysis',20.0,78.0,true),
 ('DAY115-DEMO','Product Decision Science','Uncertainty and sensitivity',15.0,64.0,true),
 ('DAY115-DEMO','Product Decision Science','Decision feedback and learning',15.0,72.0,true)
ON CONFLICT(assessment_code,factor_name) DO UPDATE SET
 product_name=EXCLUDED.product_name,weight=EXCLUDED.weight,score=EXCLUDED.score,
 evidence_available=EXCLUDED.evidence_available,assessed_at=CURRENT_TIMESTAMP;
CREATE INDEX IF NOT EXISTS idx_day_115_assessment_code ON pm_day_115_factor_assessments(assessment_code);
CREATE OR REPLACE VIEW pm_day_115_assessment_summary AS
SELECT assessment_code,product_name,ROUND(SUM(score*weight)/NULLIF(SUM(weight),0),2) weighted_score,
 CASE WHEN BOOL_OR(NOT evidence_available) OR MIN(score)<35 THEN 'BLOCK'
      WHEN SUM(score*weight)/NULLIF(SUM(weight),0)>=80 AND BOOL_AND(score>=60) THEN 'PROCEED'
      ELSE 'CONDITIONAL' END recommendation,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE NOT evidence_available),ARRAY[]::TEXT[]) missing_evidence,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<60),ARRAY[]::TEXT[]) improvement_gaps,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<35),ARRAY[]::TEXT[]) critical_gaps,
 MAX(assessed_at) last_assessed_at
FROM pm_day_115_factor_assessments GROUP BY assessment_code,product_name;
SELECT * FROM pm_day_115_assessment_summary WHERE assessment_code='DAY115-DEMO';

-- Expected net value for mutually exclusive outcomes; probabilities must sum to one.
WITH outcomes(alternative,probability,payoff,upfront_cost) AS (
 VALUES ('LIMITED PILOT',0.65::NUMERIC,180000::NUMERIC,50000::NUMERIC),
        ('LIMITED PILOT',0.35,20000,50000),
        ('FULL REDESIGN',0.45,420000,50000),
        ('FULL REDESIGN',0.55,-80000,50000)
)
SELECT alternative,ROUND(SUM(probability*payoff)-MAX(upfront_cost),2) expected_net_value,
       SUM(probability) probability_check
FROM outcomes GROUP BY alternative;

