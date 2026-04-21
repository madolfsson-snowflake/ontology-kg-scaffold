-- =============================================================================
-- closure_single_predicate.sql
-- -----------------------------------------------------------------------------
-- Precompute all (descendant, ancestor) pairs for a single transitive predicate
-- so graph traversal becomes an O(1) JOIN at query time.
--
-- Typical use: build the `subClassOf` closure for an ontology, so any question
-- about "descendants of X" becomes `WHERE ancestor_id = X`.
--
-- Placeholders:
--   <REPLACE_ENTITY>   -- short label used in the output table name (e.g. CLASS)
--   <REPLACE_EDGE_TYPE> -- the predicate IRI to traverse transitively
--                         (e.g. 'http://www.w3.org/2000/01/rdf-schema#subClassOf')
--   <REPLACE_MAX_DEPTH> -- cap on recursive depth. Default 50. Raise cautiously.
--
-- Cycle protection: we track the full ancestor path in an array and skip any
-- step that would revisit a node already on the path. This handles OWL
-- equivalent-class cycles and sloppy ontologies without looping forever.
--
-- Depth protection: MAX_DEPTH is a hard guardrail even when no cycle exists.
-- A 100K-node ontology with subClassOf typically fits well under 50 hops.
-- =============================================================================

CREATE OR REPLACE TABLE KG_<REPLACE_ENTITY>_CLOSURE AS
WITH RECURSIVE closure AS (
    -- ------------------------------------------------------------------------
    -- Base case: every direct edge of the target predicate.
    -- DESCENDANT -- EDGE --> ANCESTOR, 1 hop.
    -- ------------------------------------------------------------------------
    SELECT
        e.SOURCE_NODE_ID                                       AS DESCENDANT_ID,
        e.TARGET_NODE_ID                                       AS ANCESTOR_ID,
        1                                                      AS HOPS,
        ARRAY_CONSTRUCT(e.SOURCE_NODE_ID, e.TARGET_NODE_ID)    AS PATH,
        FALSE                                                  AS CYCLE_DETECTED
    FROM KG_EDGE e
    WHERE e.EDGE_TYPE = '<REPLACE_EDGE_TYPE>'

    UNION ALL

    -- ------------------------------------------------------------------------
    -- Recursive step: climb one more hop, guarding against cycles and depth.
    -- ------------------------------------------------------------------------
    SELECT
        c.DESCENDANT_ID,
        e.TARGET_NODE_ID,
        c.HOPS + 1,
        ARRAY_APPEND(c.PATH, e.TARGET_NODE_ID),
        ARRAY_CONTAINS(e.TARGET_NODE_ID::VARIANT, c.PATH)      AS CYCLE_DETECTED
    FROM closure c
    JOIN KG_EDGE e
      ON e.SOURCE_NODE_ID = c.ANCESTOR_ID
     AND e.EDGE_TYPE      = '<REPLACE_EDGE_TYPE>'
    WHERE c.HOPS < <REPLACE_MAX_DEPTH>
      AND c.CYCLE_DETECTED = FALSE
)
SELECT
    DESCENDANT_ID,
    ANCESTOR_ID,
    MIN(HOPS)       AS HOPS,           -- shortest-path semantic; flip to MAX if you need longest
    ANY_VALUE(PATH) AS SAMPLE_PATH     -- optional: one representative ancestor chain
FROM closure
WHERE CYCLE_DETECTED = FALSE
GROUP BY DESCENDANT_ID, ANCESTOR_ID;

-- ----------------------------------------------------------------------------
-- Clustering and comment
-- ----------------------------------------------------------------------------
ALTER TABLE KG_<REPLACE_ENTITY>_CLOSURE CLUSTER BY (ANCESTOR_ID, DESCENDANT_ID);

COMMENT ON TABLE KG_<REPLACE_ENTITY>_CLOSURE IS
    'Precomputed transitive closure over <REPLACE_EDGE_TYPE>. '
    'Query-time graph traversal becomes a simple JOIN. Cycle-safe, depth-capped at <REPLACE_MAX_DEPTH>.';

-- USAGE EXAMPLE -------------------------------------------------------------
-- Find every node that is a (transitive) descendant of a given ancestor:
--
--   SELECT d.LABEL AS DESCENDANT, c.HOPS
--   FROM KG_<REPLACE_ENTITY>_CLOSURE c
--   JOIN KG_NODE d ON d.NODE_ID = c.DESCENDANT_ID
--   WHERE c.ANCESTOR_ID = (SELECT NODE_ID FROM KG_NODE WHERE IRI = '<ANY_ANCESTOR_IRI>')
--   ORDER BY c.HOPS, d.LABEL;
--
-- Or, joined to a data product:
--
--   SELECT dp.*
--   FROM <YOUR_DATA_PRODUCT> dp
--   JOIN KG_<REPLACE_ENTITY>_CLOSURE c ON c.DESCENDANT_ID = dp.NODE_ID
--   WHERE c.ANCESTOR_ID = (SELECT NODE_ID FROM KG_NODE WHERE LABEL = '<ANCESTOR_LABEL>');
-- ---------------------------------------------------------------------------
