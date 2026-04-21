-- =============================================================================
-- closure_refresh_strategy.sql
-- -----------------------------------------------------------------------------
-- Three ways to keep a closure table current as KG_EDGE changes. Pick ONE per
-- closure table based on edge volatility and query freshness requirements.
--
-- Strategy A: FULL REBUILD (simplest)
--   - CREATE OR REPLACE TABLE ... AS SELECT ...  (the bare template)
--   - Schedule via Snowflake TASK at your cadence
--   - Best when ingestion is batched and you can tolerate rebuild latency
--   - Cost: O(N) per run, where N = closure size
--
-- Strategy B: DYNAMIC TABLE (recommended default for modest ontologies)
--   - Snowflake incrementally maintains the closure
--   - LAG controls freshness
--   - Supports recursive CTEs since Snowflake 8.x
--   - Best when edges change continuously and you want sub-hour freshness
--
-- Strategy C: MANUAL INCREMENTAL MERGE (advanced)
--   - Track new edges in a staging table
--   - MERGE into the closure table, recomputing only affected descendants
--   - Highest performance but most complex; outline only below
--
-- Replace placeholders to match your closure.
-- =============================================================================

-- ============================================================================
-- STRATEGY A: Full rebuild on a schedule
-- ============================================================================
CREATE OR REPLACE TASK REFRESH_<REPLACE_ENTITY>_CLOSURE
    WAREHOUSE = <REPLACE_WAREHOUSE>
    SCHEDULE  = 'USING CRON 0 3 * * * UTC'   -- nightly at 03:00 UTC
AS
    -- Paste the body of closure_single_predicate.sql (or multi) here.
    CREATE OR REPLACE TABLE KG_<REPLACE_ENTITY>_CLOSURE AS
    WITH RECURSIVE closure AS ( /* ... full recursive CTE ... */ )
    SELECT DESCENDANT_ID, ANCESTOR_ID, MIN(HOPS) AS HOPS
    FROM closure WHERE CYCLE_DETECTED = FALSE
    GROUP BY DESCENDANT_ID, ANCESTOR_ID;

ALTER TASK REFRESH_<REPLACE_ENTITY>_CLOSURE RESUME;


-- ============================================================================
-- STRATEGY B: Dynamic Table (recommended)
-- ============================================================================
CREATE OR REPLACE DYNAMIC TABLE KG_<REPLACE_ENTITY>_CLOSURE_DT
    TARGET_LAG = '1 hour'                 -- acceptable staleness
    WAREHOUSE  = <REPLACE_WAREHOUSE>
    REFRESH_MODE = AUTO
AS
WITH RECURSIVE closure AS (
    SELECT
        e.SOURCE_NODE_ID AS DESCENDANT_ID,
        e.TARGET_NODE_ID AS ANCESTOR_ID,
        1                AS HOPS,
        ARRAY_CONSTRUCT(e.SOURCE_NODE_ID, e.TARGET_NODE_ID) AS PATH,
        FALSE            AS CYCLE_DETECTED
    FROM KG_EDGE e
    WHERE e.EDGE_TYPE = '<REPLACE_EDGE_TYPE>'

    UNION ALL

    SELECT
        c.DESCENDANT_ID,
        e.TARGET_NODE_ID,
        c.HOPS + 1,
        ARRAY_APPEND(c.PATH, e.TARGET_NODE_ID),
        ARRAY_CONTAINS(e.TARGET_NODE_ID::VARIANT, c.PATH)
    FROM closure c
    JOIN KG_EDGE e
      ON e.SOURCE_NODE_ID = c.ANCESTOR_ID
     AND e.EDGE_TYPE      = '<REPLACE_EDGE_TYPE>'
    WHERE c.HOPS < <REPLACE_MAX_DEPTH>
      AND c.CYCLE_DETECTED = FALSE
)
SELECT DESCENDANT_ID, ANCESTOR_ID, MIN(HOPS) AS HOPS
FROM closure WHERE CYCLE_DETECTED = FALSE
GROUP BY DESCENDANT_ID, ANCESTOR_ID;

-- Check freshness
SHOW DYNAMIC TABLES LIKE 'KG_<REPLACE_ENTITY>_CLOSURE_DT';


-- ============================================================================
-- STRATEGY C: Manual incremental MERGE (outline only)
-- ============================================================================
-- Conceptual pattern. Fill in for your closure key set.
--
-- 1. Staging: every ingest writes to KG_EDGE_STAGING with the same schema as KG_EDGE.
-- 2. Compute NEW_EDGES = KG_EDGE_STAGING that are not already in KG_EDGE.
-- 3. For each new edge (s, p, o), the AFFECTED DESCENDANT SET is:
--      {s} UNION {x : x has s as ancestor in current closure}
--    (Inserting an edge can only shorten paths; removing one can lengthen them.)
-- 4. Recompute closure rows FOR THOSE DESCENDANTS ONLY, then MERGE:
--
--    MERGE INTO KG_<REPLACE_ENTITY>_CLOSURE tgt
--    USING <recomputed_subset> src
--       ON tgt.DESCENDANT_ID = src.DESCENDANT_ID
--      AND tgt.ANCESTOR_ID   = src.ANCESTOR_ID
--    WHEN MATCHED     THEN UPDATE SET HOPS = LEAST(tgt.HOPS, src.HOPS)
--    WHEN NOT MATCHED THEN INSERT (DESCENDANT_ID, ANCESTOR_ID, HOPS)
--         VALUES (src.DESCENDANT_ID, src.ANCESTOR_ID, src.HOPS);
--
-- Deletion is harder: removing an edge may require recomputing the entire
-- component. For most use cases, Strategy B (Dynamic Table) is simpler and
-- sufficient.
--
-- Only implement Strategy C if benchmarks show Strategy B cannot meet your
-- freshness or cost targets.
