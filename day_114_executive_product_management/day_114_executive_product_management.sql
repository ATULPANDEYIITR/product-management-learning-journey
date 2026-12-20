/*
 Day 114: Executive Product Management
 PostgreSQL factor table, demonstration assessment, and decision summary.
*/
CREATE TABLE IF NOT EXISTS pm_day_114_factor_assessments(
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
INSERT INTO pm_day_114_factor_assessments(assessment_code,product_name,factor_name,weight,score,evidence_available)
VALUES
 ('DAY114-DEMO','Executive Product Management','Strategic narrative',20.0,85.0,true),
 ('DAY114-DEMO','Executive Product Management','Investment case quality',20.0,78.0,true),
 ('DAY114-DEMO','Executive Product Management','Portfolio and capital allocation',15.0,72.0,true),
 ('DAY114-DEMO','Executive Product Management','Executive and board reporting',15.0,75.0,true),
 ('DAY114-DEMO','Executive Product Management','Risk and governance',15.0,68.0,true),
 ('DAY114-DEMO','Executive Product Management','Outcome accountability',15.0,80.0,true)
ON CONFLICT(assessment_code,factor_name) DO UPDATE SET
 product_name=EXCLUDED.product_name,weight=EXCLUDED.weight,score=EXCLUDED.score,
 evidence_available=EXCLUDED.evidence_available,assessed_at=CURRENT_TIMESTAMP;
CREATE INDEX IF NOT EXISTS idx_day_114_assessment_code ON pm_day_114_factor_assessments(assessment_code);
CREATE OR REPLACE VIEW pm_day_114_assessment_summary AS
SELECT assessment_code,product_name,ROUND(SUM(score*weight)/NULLIF(SUM(weight),0),2) weighted_score,
 CASE WHEN BOOL_OR(NOT evidence_available) OR MIN(score)<35 THEN 'BLOCK'
      WHEN SUM(score*weight)/NULLIF(SUM(weight),0)>=80 AND BOOL_AND(score>=60) THEN 'PROCEED'
      ELSE 'CONDITIONAL' END recommendation,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE NOT evidence_available),ARRAY[]::TEXT[]) missing_evidence,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<60),ARRAY[]::TEXT[]) improvement_gaps,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<35),ARRAY[]::TEXT[]) critical_gaps,
 MAX(assessed_at) last_assessed_at
FROM pm_day_114_factor_assessments GROUP BY assessment_code,product_name;
SELECT * FROM pm_day_114_assessment_summary WHERE assessment_code='DAY114-DEMO';

-- Example NPV: initial investment 250,000; annual cash flows over three periods.
WITH assumptions AS (
 SELECT 250000::NUMERIC initial_investment,0.12::NUMERIC discount_rate,
        ARRAY[100000,120000,140000]::NUMERIC[] cash_flows
)
SELECT ROUND(-initial_investment+
 (SELECT SUM(flow/POWER(1+discount_rate,period))
  FROM UNNEST(cash_flows) WITH ORDINALITY AS f(flow,period)),2) AS net_present_value
FROM assumptions;

