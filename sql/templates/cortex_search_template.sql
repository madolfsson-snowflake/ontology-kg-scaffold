-- =============================================================================
-- cortex_search_template.sql
-- -----------------------------------------------------------------------------
-- Cortex Search service over KG_NODE.LABEL for fuzzy, semantic lookup of
-- ontology entities by natural language.
--
-- Used alongside the Semantic View: Analyst handles structured/aggregation
-- queries; Search handles "find me the node that matches this phrase".
--
-- Placeholders:
--   <REPLACE_SERVICE_NAME>   -- e.g. KG_NODE_SEARCH
--   <REPLACE_WAREHOUSE>      -- warehouse used to build the index
--   <REPLACE_TARGET_LAG>     -- index freshness (e.g. '1 hour')
--
-- Tested against Snowflake 8.x Cortex Search syntax.
-- =============================================================================

CREATE OR REPLACE CORTEX SEARCH SERVICE <REPLACE_SERVICE_NAME>
    ON LABEL
    ATTRIBUTES NODE_ID, IRI, NODE_TYPE
    WAREHOUSE  = <REPLACE_WAREHOUSE>
    TARGET_LAG = '<REPLACE_TARGET_LAG>'
    COMMENT    = 'Semantic search over ontology node labels.'
AS (
    SELECT
        NODE_ID,
        IRI,
        LABEL,
        ARRAY_TO_STRING(NODE_TYPE, ', ') AS NODE_TYPE
    FROM KG_NODE
    WHERE LABEL IS NOT NULL
);

-- USAGE EXAMPLE -------------------------------------------------------------
-- Search for concepts matching a phrase, returning the top matches:
--
--   SELECT PARSE_JSON(
--       SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
--           '<REPLACE_SERVICE_NAME>',
--           '{"query": "<your natural-language term>", "limit": 5}'
--       )
--   );
--
-- In practice, Cortex Agent orchestrates these calls; see cortex_agent_template.sql.
-- ---------------------------------------------------------------------------

SHOW CORTEX SEARCH SERVICES LIKE '<REPLACE_SERVICE_NAME>';
