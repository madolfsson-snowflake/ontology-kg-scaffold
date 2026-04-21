-- =============================================================================
-- closure_multi_predicate.sql
-- -----------------------------------------------------------------------------
-- Transitive closure over a SET of predicates, composed together.
--
-- Example use case: an anatomy ontology where "X is_a Y" and "X part_of Y"
-- both contribute to the hierarchy. A query like "all cells in the nervous
-- system" needs to traverse both predicates interchangeably.
--
-- Placeholders:
--   <REPLACE_ENTITY>       -- short label for the output table name (e.g. ANATOMY)
--   <REPLACE_EDGE_TYPES>   -- array of predicate IRIs:
--       ('http://www.w3.org/2000/01/rdf-schema#subClassOf',
--        'http://purl.obolibrary.org/obo/BFO_0000050' /* part_of */)
--   <REPLACE_MAX_DEPTH>    -- depth cap (default 50)
--
-- Output adds EDGE_TYPES_IN_PATH so consumers can see which predicates were
-- used to reach each ancestor.
--
-- Cycle and depth protection identical to single-predicate variant.
-- =============================================================================

CREATE OR REPLACE TABLE KG_<REPLACE_ENTITY>_CLOSURE AS
WITH RECURSIVE closure AS (
    -- Base case: any direct edge whose predicate is in the allowed set.
    SELECT
        e.SOURCE_NODE_ID                                                   AS DESCENDANT_ID,
        e.TARGET_NODE_ID                                                   AS ANCESTOR_ID,
        1                                                                  AS HOPS,
        ARRAY_CONSTRUCT(e.SOURCE_NODE_ID, e.TARGET_NODE_ID)                AS PATH,
        ARRAY_CONSTRUCT(e.EDGE_TYPE)                                       AS EDGE_TYPES_IN_PATH,
        FALSE                                                              AS CYCLE_DETECTED
    FROM KG_EDGE e
    WHERE e.EDGE_TYPE IN <REPLACE_EDGE_TYPES>

    UNION ALL

    -- Recursive step: any allowed edge extends the current path.
    SELECT
        c.DESCENDANT_ID,
        e.TARGET_NODE_ID,
        c.HOPS + 1,
        ARRAY_APPEND(c.PATH, e.TARGET_NODE_ID),
        ARRAY_APPEND(c.EDGE_TYPES_IN_PATH, e.EDGE_TYPE),
        ARRAY_CONTAINS(e.TARGET_NODE_ID::VARIANT, c.PATH)                  AS CYCLE_DETECTED
    FROM closure c
    JOIN KG_EDGE e
      ON e.SOURCE_NODE_ID = c.ANCESTOR_ID
     AND e.EDGE_TYPE IN <REPLACE_EDGE_TYPES>
    WHERE c.HOPS < <REPLACE_MAX_DEPTH>
      AND c.CYCLE_DETECTED = FALSE
)
SELECT
    DESCENDANT_ID,
    ANCESTOR_ID,
    MIN(HOPS)                    AS HOPS,
    ANY_VALUE(PATH)              AS SAMPLE_PATH,
    ANY_VALUE(EDGE_TYPES_IN_PATH) AS SAMPLE_EDGE_TYPES_IN_PATH
FROM closure
WHERE CYCLE_DETECTED = FALSE
GROUP BY DESCENDANT_ID, ANCESTOR_ID;

ALTER TABLE KG_<REPLACE_ENTITY>_CLOSURE CLUSTER BY (ANCESTOR_ID, DESCENDANT_ID);

COMMENT ON TABLE KG_<REPLACE_ENTITY>_CLOSURE IS
    'Composed transitive closure over multiple predicates. Cycle-safe, depth-capped.';

-- USAGE EXAMPLE -------------------------------------------------------------
-- Find descendants reached via any combination of the chosen predicates:
--
--   SELECT d.LABEL AS DESCENDANT, c.HOPS, c.SAMPLE_EDGE_TYPES_IN_PATH
--   FROM KG_<REPLACE_ENTITY>_CLOSURE c
--   JOIN KG_NODE d ON d.NODE_ID = c.DESCENDANT_ID
--   WHERE c.ANCESTOR_ID = (SELECT NODE_ID FROM KG_NODE WHERE IRI = '<ANY_ANCESTOR_IRI>')
--   ORDER BY c.HOPS;
-- ---------------------------------------------------------------------------
