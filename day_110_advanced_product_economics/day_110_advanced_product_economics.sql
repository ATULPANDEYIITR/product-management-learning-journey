/*
 Day 110: Advanced Product Economics
 PostgreSQL assessment table, sample records, and summary view.
 Values are illustrative and should be replaced with traceable evidence.
*/
CREATE TABLE IF NOT EXISTS pm_day_110_factor_assessments (
 assessment_code TEXT NOT NULL,
 product_name TEXT NOT NULL,
 factor_name TEXT NOT NULL,
 weight NUMERIC(8,2) NOT NULL CHECK(weight>0),
 score NUMERIC(5,2) NOT NULL CHECK(score BETWEEN 0 AND 100),
 evidence_available BOOLEAN NOT NULL,
 assessed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 PRIMARY KEY(assessment_code,factor_name),
 CHECK(length(trim(assessment_code))>0),
 CHECK(length(trim(product_name))>0),
 CHECK(length(trim(factor_name))>0)
);
INSERT INTO pm_day_110_factor_assessments(assessment_code,product_name,factor_name,weight,score,evidence_available)
VALUES
 ('DAY110-DEMO','Advanced Product Economics','Contribution margin quality',20.0,74.0,true),
 ('DAY110-DEMO','Advanced Product Economics','LTV and retention assumptions',20.0,82.0,true),
 ('DAY110-DEMO','Advanced Product Economics','CAC payback',15.0,70.0,true),
 ('DAY110-DEMO','Advanced Product Economics','Churn and expansion quality',15.0,65.0,true),
 ('DAY110-DEMO','Advanced Product Economics','Cost visibility',15.0,72.0,true),
 ('DAY110-DEMO','Advanced Product Economics','Pricing sensitivity',15.0,60.0,true)
ON CONFLICT(assessment_code,factor_name) DO UPDATE SET
 product_name=EXCLUDED.product_name,weight=EXCLUDED.weight,score=EXCLUDED.score,
 evidence_available=EXCLUDED.evidence_available,assessed_at=CURRENT_TIMESTAMP;
CREATE INDEX IF NOT EXISTS idx_day_110_assessment_code ON pm_day_110_factor_assessments(assessment_code);
CREATE OR REPLACE VIEW pm_day_110_assessment_summary AS
SELECT assessment_code,product_name,
 ROUND(SUM(score*weight)/NULLIF(SUM(weight),0),2) weighted_score,
 CASE WHEN BOOL_OR(NOT evidence_available) OR MIN(score)<35 THEN 'BLOCK'
      WHEN SUM(score*weight)/NULLIF(SUM(weight),0)>=80 AND BOOL_AND(score>=60) THEN 'PROCEED'
      ELSE 'CONDITIONAL' END recommendation,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE NOT evidence_available),ARRAY[]::TEXT[]) missing_evidence,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<60),ARRAY[]::TEXT[]) improvement_gaps,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<35),ARRAY[]::TEXT[]) critical_gaps,
 MAX(assessed_at) last_assessed_at
FROM pm_day_110_factor_assessments GROUP BY assessment_code,product_name;
SELECT * FROM pm_day_110_assessment_summary WHERE assessment_code='DAY110-DEMO';

-- Simplified monthly subscription assumptions; replace with cohort-derived inputs.
WITH assumptions AS (
 SELECT 120.00::NUMERIC arpu,30.00::NUMERIC variable_cost,240.00::NUMERIC cac,0.05::NUMERIC monthly_churn
), economics AS (SELECT *,arpu-variable_cost contribution FROM assumptions)
SELECT contribution,ROUND(contribution/NULLIF(arpu,0)*100,2) gross_margin_pct,
 ROUND(contribution/NULLIF(monthly_churn,0),2) simplified_ltv,
 ROUND((contribution/NULLIF(monthly_churn,0))/NULLIF(cac,0),2) ltv_to_cac,
 ROUND(cac/NULLIF(contribution,0),2) cac_payback_months FROM economics;

