-- =============================================================================
-- 01_setup_environment.sql
-- -----------------------------------------------------------------------------
-- Creates the database, schema, warehouse, and internal stage required to host
-- the RDF ingestion scaffold.
--
-- Prerequisites: ACCOUNTADMIN (or equivalent) for initial setup.
-- Idempotent: safe to re-run; uses CREATE OR REPLACE / IF NOT EXISTS.
--
-- ---- CUSTOMIZE THESE BEFORE RUNNING ----
-- =============================================================================

-- Edit these SQL variables once, then run the script. All other scripts in the
-- sql/ folder assume the same database.schema.
SET DATABASE_NAME  = 'KG_SCAFFOLD';
SET SCHEMA_NAME    = 'ONTOLOGY';
SET WAREHOUSE_NAME = 'KG_WH';
SET STAGE_NAME     = 'ONTOLOGY_STAGE';

-- -----------------------------------------------------------------------------
-- Warehouse: small and auto-suspending. Resize upward for large ontologies.
-- -----------------------------------------------------------------------------
CREATE WAREHOUSE IF NOT EXISTS IDENTIFIER($WAREHOUSE_NAME)
    WITH WAREHOUSE_SIZE   = 'XSMALL'
         AUTO_SUSPEND      = 60
         AUTO_RESUME       = TRUE
         INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Warehouse for RDF ingestion scaffold.';

USE WAREHOUSE IDENTIFIER($WAREHOUSE_NAME);

-- -----------------------------------------------------------------------------
-- Database and schema
-- -----------------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS IDENTIFIER($DATABASE_NAME)
    COMMENT = 'Scaffold for RDF/OWL ingestion and knowledge graph queries.';
USE DATABASE IDENTIFIER($DATABASE_NAME);

CREATE SCHEMA IF NOT EXISTS IDENTIFIER($SCHEMA_NAME)
    COMMENT = 'Node/edge graph storage, closure tables, data products, and semantic view layer.';
USE SCHEMA IDENTIFIER($SCHEMA_NAME);

-- -----------------------------------------------------------------------------
-- Internal stage for ontology files and Python package zip
-- -----------------------------------------------------------------------------
CREATE STAGE IF NOT EXISTS IDENTIFIER($STAGE_NAME)
    COMMENT = 'Staging area for ontology files (.ttl, .owl, .rdf) and the rdf_ingest package.';

-- -----------------------------------------------------------------------------
-- Verify
-- -----------------------------------------------------------------------------
SHOW WAREHOUSES LIKE $WAREHOUSE_NAME;
SHOW DATABASES  LIKE $DATABASE_NAME;
SHOW SCHEMAS    LIKE $SCHEMA_NAME    IN DATABASE IDENTIFIER($DATABASE_NAME);
SHOW STAGES     LIKE $STAGE_NAME     IN SCHEMA IDENTIFIER($SCHEMA_NAME);
