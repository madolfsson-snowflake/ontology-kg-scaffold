-- =============================================================================
-- data_product_template.sql
-- -----------------------------------------------------------------------------
-- Pattern: link any domain data product to the knowledge graph via NODE_ID FK.
--
-- Replace the placeholders marked <REPLACE_...> with your domain's entity and
-- columns. Once populated, cross-product queries expand across the ontology
-- hierarchy via the closure table (see closure_single_predicate.sql).
--
-- Why NODE_ID, not a domain string?
--   * Ontology labels change (synonyms, relabels) but IRIs are stable.
--   * Joining on NODE_ID enables closure-table expansion ("all descendants of X").
--   * Slowly-changing vocabulary is absorbed by the ontology layer, not your data product.
-- =============================================================================

-- Step 1: Create your data product table with a NODE_ID column pointing at KG_NODE.
CREATE OR REPLACE TABLE <REPLACE_DATA_PRODUCT_TABLE> (
    <REPLACE_PRIMARY_KEY>  STRING       NOT NULL COMMENT 'Your domain identifier',
    NODE_ID                STRING       NOT NULL COMMENT 'FK -> KG_NODE.NODE_ID',
    -- Add your domain columns below
    <REPLACE_COLUMN_1>     <REPLACE_TYPE_1>       COMMENT 'e.g. measurement, timestamp, metric',
    <REPLACE_COLUMN_2>     <REPLACE_TYPE_2>,
    CREATED_AT             TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    CONSTRAINT PK_<REPLACE_DATA_PRODUCT_TABLE>      PRIMARY KEY (<REPLACE_PRIMARY_KEY>),
    CONSTRAINT FK_<REPLACE_DATA_PRODUCT_TABLE>_NODE FOREIGN KEY (NODE_ID) REFERENCES KG_NODE(NODE_ID)
)
CLUSTER BY (NODE_ID)
COMMENT = 'Domain data product linked to the ontology via NODE_ID.';

-- Step 2: Populate NODE_ID by joining on IRI or LABEL.
--         Option A: exact IRI match (preferred -- unambiguous, stable)
INSERT INTO <REPLACE_DATA_PRODUCT_TABLE> (<REPLACE_PRIMARY_KEY>, NODE_ID, <REPLACE_COLUMN_1>)
SELECT
    src.<REPLACE_SOURCE_PK>,
    n.NODE_ID,
    src.<REPLACE_SOURCE_VALUE>
FROM <REPLACE_STAGING_TABLE> src
JOIN KG_NODE n
  ON n.IRI = src.<REPLACE_SOURCE_IRI_COLUMN>;

-- Step 2 alternative (Option B: case-insensitive label match; weaker but useful when
-- your source doesn't track IRIs yet):
-- INSERT INTO <REPLACE_DATA_PRODUCT_TABLE> (<REPLACE_PRIMARY_KEY>, NODE_ID, <REPLACE_COLUMN_1>)
-- SELECT
--     src.<REPLACE_SOURCE_PK>,
--     n.NODE_ID,
--     src.<REPLACE_SOURCE_VALUE>
-- FROM <REPLACE_STAGING_TABLE> src
-- JOIN KG_NODE n
--   ON UPPER(n.LABEL) = UPPER(src.<REPLACE_SOURCE_LABEL_COLUMN>)
--  AND ARRAY_CONTAINS('<REPLACE_EXPECTED_NODE_TYPE>'::VARIANT, n.NODE_TYPE);

-- USAGE EXAMPLE -------------------------------------------------------------
-- After loading, you can already query directly:
--
--   SELECT dp.*, n.LABEL, n.NODE_TYPE
--   FROM <REPLACE_DATA_PRODUCT_TABLE> dp
--   JOIN KG_NODE n ON n.NODE_ID = dp.NODE_ID;
--
-- But the real payoff comes from joining to a closure table for hierarchical
-- expansion -- see cross_product_view_template.sql.
-- ---------------------------------------------------------------------------
