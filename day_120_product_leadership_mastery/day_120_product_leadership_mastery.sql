/*
 Day 120: Product Leadership Mastery
 Integrated product leadership capability assessment in PostgreSQL.
 Example scores are educational and should be replaced with evidence.
*/
CREATE TABLE IF NOT EXISTS pm_day_120_leadership_capabilities(
 review_code TEXT NOT NULL,portfolio_name TEXT NOT NULL,capability TEXT NOT NULL,
 weight NUMERIC(8,2) NOT NULL CHECK(weight>0),
 score NUMERIC(5,2) NOT NULL CHECK(score BETWEEN 0 AND 100),
 evidence_available BOOLEAN NOT NULL,
 reviewed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 PRIMARY KEY(review_code,capability),
 CHECK(length(trim(review_code))>0),CHECK(length(trim(portfolio_name))>0),CHECK(length(trim(capability))>0)
);
INSERT INTO pm_day_120_leadership_capabilities(review_code,portfolio_name,capability,weight,score,evidence_available)
VALUES
 ('DAY120-DEMO','Product Leadership Mastery','Strategy and portfolio stewardship',20.0,85.0,true),
 ('DAY120-DEMO','Product Leadership Mastery','Customer and market understanding',15.0,82.0,true),
 ('DAY120-DEMO','Product Leadership Mastery','Product delivery and execution',15.0,78.0,true),
 ('DAY120-DEMO','Product Leadership Mastery','Data and decision science',15.0,75.0,true),
 ('DAY120-DEMO','Product Leadership Mastery','Financial stewardship',15.0,72.0,true),
 ('DAY120-DEMO','Product Leadership Mastery','Team leadership and influence',10.0,80.0,true),
 ('DAY120-DEMO','Product Leadership Mastery','Responsible governance and risk',10.0,78.0,true)
ON CONFLICT(review_code,capability) DO UPDATE SET
 portfolio_name=EXCLUDED.portfolio_name,weight=EXCLUDED.weight,score=EXCLUDED.score,
 evidence_available=EXCLUDED.evidence_available,reviewed_at=CURRENT_TIMESTAMP;
CREATE OR REPLACE VIEW pm_day_120_leadership_summary AS
SELECT review_code,portfolio_name,
 ROUND(SUM(weight*score)/NULLIF(SUM(weight),0),2) integrated_score,
 CASE WHEN BOOL_OR(NOT evidence_available) OR MIN(score)<35 THEN 'BLOCK'
      WHEN SUM(weight*score)/NULLIF(SUM(weight),0)>=80 AND BOOL_AND(score>=70) THEN 'READY FOR REVIEW'
      ELSE 'DEVELOPMENT REQUIRED' END assessment_status,
 COALESCE(ARRAY_AGG(capability ORDER BY capability) FILTER(WHERE NOT evidence_available),ARRAY[]::TEXT[]) missing_evidence,
 COALESCE(ARRAY_AGG(capability ORDER BY capability) FILTER(WHERE score<70),ARRAY[]::TEXT[]) development_priorities,
 COALESCE(ARRAY_AGG(capability ORDER BY capability) FILTER(WHERE score<35),ARRAY[]::TEXT[]) critical_gaps,
 MAX(reviewed_at) last_reviewed_at
FROM pm_day_120_leadership_capabilities
GROUP BY review_code,portfolio_name;
SELECT * FROM pm_day_120_leadership_summary WHERE review_code='DAY120-DEMO';
