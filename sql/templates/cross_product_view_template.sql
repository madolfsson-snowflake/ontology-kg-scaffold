-- =============================================================================
-- cross_product_view_template.sql
-- -----------------------------------------------------------------------------
-- The payoff template: join a data product to a closure table so queries
-- "expand" across the ontology hierarchy with a simple JOIN.
--
-- Placeholders:
--   <REPLACE_VIEW_NAME>           -- e.g. V_<ENTITY>_WITH_ANCESTORS
--   <REPLACE_DATA_PRODUCT_TABLE>  -- the data product table linked via NODE_ID
--   <REPLACE_CLOSURE_TABLE>       -- e.g. KG_CLASS_CLOSURE
-- =============================================================================

-- ----------------------------------------------------------------------------
-- View A: every data product row, annotated with every ancestor.
-- Use when you want to filter by any level of the hierarchy.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW <REPLACE_VIEW_NAME> AS
SELECT
    dp.*,
    c.ANCESTOR_ID,
    an.LABEL AS ANCESTOR_LABEL,
    an.IRI   AS ANCESTOR_IRI,
    c.HOPS
FROM <REPLACE_DATA_PRODUCT_TABLE> dp
JOIN <REPLACE_CLOSURE_TABLE> c ON c.DESCENDANT_ID = dp.NODE_ID
JOIN KG_NODE an                ON an.NODE_ID      = c.ANCESTOR_ID
UNION ALL
-- Include the entity itself as its own 0-hop "ancestor" for symmetry.
SELECT
    dp.*,
    dp.NODE_ID AS ANCESTOR_ID,
    n.LABEL    AS ANCESTOR_LABEL,
    n.IRI      AS ANCESTOR_IRI,
    0          AS HOPS
FROM <REPLACE_DATA_PRODUCT_TABLE> dp
JOIN KG_NODE n ON n.NODE_ID = dp.NODE_ID;

-- USAGE EXAMPLE -------------------------------------------------------------
-- "Give me all data product rows linked to any descendant of <SOME_ANCESTOR>":
--
--   SELECT *
--   FROM <REPLACE_VIEW_NAME>
--   WHERE ANCESTOR_LABEL = '<SOME_ANCESTOR_LABEL>';
--
-- This is the JOIN that replaces runtime recursion. Without the closure table,
-- the same query would require a recursive CTE for every question -- expensive,
-- hard for Cortex Analyst to generate correctly, and slow on large ontologies.
-- ---------------------------------------------------------------------------

-- ----------------------------------------------------------------------------
-- View B: summary metric -- data product row count rolled up by ancestor.
-- Useful for Cortex Analyst drill-down questions.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW <REPLACE_VIEW_NAME>_BY_ANCESTOR AS
SELECT
    an.NODE_ID           AS ANCESTOR_ID,
    an.LABEL             AS ANCESTOR_LABEL,
    COUNT(DISTINCT dp.NODE_ID) AS DESCENDANT_ENTITY_COUNT,
    COUNT(*)             AS DATA_PRODUCT_ROW_COUNT
FROM <REPLACE_DATA_PRODUCT_TABLE> dp
JOIN <REPLACE_CLOSURE_TABLE> c ON c.DESCENDANT_ID = dp.NODE_ID
JOIN KG_NODE an                ON an.NODE_ID      = c.ANCESTOR_ID
GROUP BY an.NODE_ID, an.LABEL;

-- ANTI-PATTERN WARNING -------------------------------------------------------
-- DO NOT write this at query time instead of using the closure table:
--
--   WITH RECURSIVE ancestors AS (...)
--   SELECT * FROM <data_product> JOIN ancestors ON ...
--
-- You will pay the recursion cost on every query, Cortex Analyst will
-- struggle to generate it correctly, and it won't parallelize well.
-- The closure table is the whole point -- precompute once, JOIN forever.
-- ---------------------------------------------------------------------------
