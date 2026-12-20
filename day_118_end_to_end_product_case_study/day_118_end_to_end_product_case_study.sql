/*
 Day 118: End-to-End Product Case Study
 PostgreSQL factor assessment and topic-specific decision-support query.
*/
CREATE TABLE IF NOT EXISTS pm_day_118_factor_assessments(
 assessment_code TEXT NOT NULL,product_name TEXT NOT NULL,factor_name TEXT NOT NULL,
 weight NUMERIC(8,2) NOT NULL CHECK(weight>0),score NUMERIC(5,2) NOT NULL CHECK(score BETWEEN 0 AND 100),
 evidence_available BOOLEAN NOT NULL,assessed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 PRIMARY KEY(assessment_code,factor_name),
 CHECK(length(trim(assessment_code))>0),CHECK(length(trim(product_name))>0),CHECK(length(trim(factor_name))>0)
);
INSERT INTO pm_day_118_factor_assessments(assessment_code,product_name,factor_name,weight,score,evidence_available) VALUES
 ('DAY118-DEMO','End-to-End Product Case Study','Discovery evidence',15.0,82.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','Problem validation',15.0,78.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','Target segment and value proposition',10.0,80.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','Solution design and PRD',15.0,75.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','Prioritization and roadmap',15.0,72.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','Analytics and success measures',15.0,70.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','GTM and launch readiness',10.0,68.0,true),
 ('DAY118-DEMO','End-to-End Product Case Study','Governance and risk',5.0,75.0,true)
ON CONFLICT(assessment_code,factor_name) DO UPDATE SET product_name=EXCLUDED.product_name,
 weight=EXCLUDED.weight,score=EXCLUDED.score,evidence_available=EXCLUDED.evidence_available,assessed_at=CURRENT_TIMESTAMP;
CREATE INDEX IF NOT EXISTS idx_day_118_assessment_code ON pm_day_118_factor_assessments(assessment_code);
CREATE OR REPLACE VIEW pm_day_118_assessment_summary AS
SELECT assessment_code,product_name,ROUND(SUM(score*weight)/NULLIF(SUM(weight),0),2) weighted_score,
 CASE WHEN BOOL_OR(NOT evidence_available) OR MIN(score)<35 THEN 'BLOCK'
      WHEN SUM(score*weight)/NULLIF(SUM(weight),0)>=80 AND BOOL_AND(score>=60) THEN 'PROCEED'
      ELSE 'CONDITIONAL' END recommendation,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE NOT evidence_available),ARRAY[]::TEXT[]) missing_evidence,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<60),ARRAY[]::TEXT[]) improvement_gaps,
 COALESCE(ARRAY_AGG(factor_name ORDER BY factor_name) FILTER(WHERE score<35),ARRAY[]::TEXT[]) critical_gaps,
 MAX(assessed_at) last_assessed_at
FROM pm_day_118_factor_assessments GROUP BY assessment_code,product_name;
SELECT * FROM pm_day_118_assessment_summary WHERE assessment_code='DAY118-DEMO';

-- VendorFlow MVP prioritization example: RICE = reach x impact x confidence / effort.
WITH backlog(item,reach,impact,confidence,effort) AS (
 VALUES ('Secure supplier invitation',90::NUMERIC,2.0::NUMERIC,0.80::NUMERIC,3.0::NUMERIC),
        ('Purchase-order status timeline',80,2.0,0.85,5.0),
        ('Supplier analytics report',60,1.5,0.70,4.0),
        ('Collaboration notes',50,1.2,0.70,2.0)
)
SELECT item,ROUND(reach*impact*confidence/NULLIF(effort,0),2) AS rice_score
FROM backlog ORDER BY rice_score DESC;

