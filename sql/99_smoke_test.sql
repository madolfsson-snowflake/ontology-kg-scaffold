-- =============================================================================
-- 99_smoke_test.sql
-- -----------------------------------------------------------------------------
-- Minimal end-to-end check after ingestion. Run this immediately after calling
-- SP_INGEST_ONTOLOGY to confirm tables are populated and queries work.
--
-- Prerequisites: 01-03 have run, and at least one CALL SP_INGEST_ONTOLOGY(...)
-- has completed successfully.
-- =============================================================================

-- 1. Row counts
SELECT 'KG_NODE' AS TABLE_NAME, COUNT(*) AS ROW_COUNT FROM KG_NODE
UNION ALL
SELECT 'KG_EDGE', COUNT(*) FROM KG_EDGE;

-- 2. Node-type distribution (top 20)
SELECT
    t.VALUE::STRING AS NODE_TYPE,
    COUNT(*)        AS N
FROM KG_NODE, LATERAL FLATTEN(input => NODE_TYPE) t
GROUP BY 1
ORDER BY N DESC
LIMIT 20;

-- 3. Edge-type distribution (top 20)
SELECT EDGE_TYPE, COUNT(*) AS N
FROM KG_EDGE
GROUP BY EDGE_TYPE
ORDER BY N DESC
LIMIT 20;

-- 4. Sample nodes with a label
SELECT NODE_ID, IRI, LABEL, NODE_TYPE
FROM KG_NODE
WHERE LABEL IS NOT NULL
LIMIT 5;

-- 5. Orphan check: every edge endpoint must exist in KG_NODE
SELECT COUNT(*) AS ORPHAN_EDGES
FROM KG_EDGE e
WHERE NOT EXISTS (SELECT 1 FROM KG_NODE n WHERE n.NODE_ID = e.SOURCE_NODE_ID)
   OR NOT EXISTS (SELECT 1 FROM KG_NODE n WHERE n.NODE_ID = e.TARGET_NODE_ID);
-- Expected: 0
