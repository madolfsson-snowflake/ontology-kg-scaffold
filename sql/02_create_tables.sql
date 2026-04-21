-- =============================================================================
-- 02_create_tables.sql
-- -----------------------------------------------------------------------------
-- Core graph storage: KG_NODE and KG_EDGE.
--
-- The rdf_ingest Python package produces rows that match these schemas exactly.
-- Do not rename columns without updating rdf_ingest/loader.py (SnowparkLoader).
--
-- Prerequisites: run 01_setup_environment.sql first.
-- =============================================================================

-- KG_NODE: one row per ontology entity (Class, Individual, Property, etc.).
CREATE OR REPLACE TABLE KG_NODE (
    NODE_ID      STRING        NOT NULL COMMENT 'md5(iri), stable across ingests',
    IRI          STRING        NOT NULL COMMENT 'Full IRI (or skolemized blank-node IRI)',
    NODE_TYPE    ARRAY                   COMMENT 'All rdf:type values for this node',
    LABEL        STRING                  COMMENT 'Preferred human label (rdfs:label by default)',
    PROPERTIES   VARIANT                 COMMENT 'Literal-valued triples: predicate_iri -> [{value,datatype,lang}]',
    CREATED_AT   TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT   TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    CONSTRAINT PK_KG_NODE PRIMARY KEY (NODE_ID)
)
CLUSTER BY (NODE_ID)
COMMENT = 'Ontology nodes. Populated by SP_INGEST_ONTOLOGY.';

-- KG_EDGE: one row per (subject, predicate, object) triple where object is an IRI.
CREATE OR REPLACE TABLE KG_EDGE (
    EDGE_ID         STRING        NOT NULL COMMENT 'md5(source || predicate || target), dedupes repeat edges',
    SOURCE_NODE_ID  STRING        NOT NULL COMMENT 'FK -> KG_NODE.NODE_ID (subject)',
    TARGET_NODE_ID  STRING        NOT NULL COMMENT 'FK -> KG_NODE.NODE_ID (object)',
    EDGE_TYPE       STRING        NOT NULL COMMENT 'Predicate IRI (e.g., rdfs:subClassOf)',
    PROPERTIES      VARIANT                 COMMENT 'Reserved for edge-level metadata',
    CREATED_AT      TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    CONSTRAINT PK_KG_EDGE PRIMARY KEY (EDGE_ID),
    CONSTRAINT FK_KG_EDGE_SOURCE FOREIGN KEY (SOURCE_NODE_ID) REFERENCES KG_NODE(NODE_ID),
    CONSTRAINT FK_KG_EDGE_TARGET FOREIGN KEY (TARGET_NODE_ID) REFERENCES KG_NODE(NODE_ID)
)
CLUSTER BY (EDGE_TYPE, SOURCE_NODE_ID)
COMMENT = 'Ontology edges. Cluster key optimizes typical "traverse this predicate" scans.';

-- Quick sanity check (rows expected: 0 immediately after creation)
SELECT 'KG_NODE' AS TABLE_NAME, COUNT(*) AS ROW_COUNT FROM KG_NODE
UNION ALL
SELECT 'KG_EDGE', COUNT(*) FROM KG_EDGE;
