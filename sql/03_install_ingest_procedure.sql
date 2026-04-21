-- =============================================================================
-- 03_install_ingest_procedure.sql
-- -----------------------------------------------------------------------------
-- Installs SP_INGEST_ONTOLOGY as a Snowpark Python stored procedure.
--
-- The procedure imports the rdf_ingest package (uploaded as a zip to
-- @ONTOLOGY_STAGE/packages/), reads a YAML config from a stage path, parses
-- the RDF/OWL file with rdflib, and writes rows to KG_NODE and KG_EDGE.
--
-- DEPLOYMENT PREREQUISITES (run scripts/deploy.sh or do these manually):
--   1. From repo root: zip the package
--        cd src && zip -r ../rdf_ingest.zip rdf_ingest && cd ..
--   2. Upload to the stage:
--        PUT file://rdf_ingest.zip @ONTOLOGY_STAGE/packages/ AUTO_COMPRESS=FALSE OVERWRITE=TRUE;
--   3. Upload your config and ontology:
--        PUT file://my_config.yaml   @ONTOLOGY_STAGE/configs/  AUTO_COMPRESS=FALSE OVERWRITE=TRUE;
--        PUT file://my_ontology.ttl  @ONTOLOGY_STAGE/ontologies/ AUTO_COMPRESS=FALSE OVERWRITE=TRUE;
--   4. Run this script to install the SP.
--   5. Call it:
--        CALL SP_INGEST_ONTOLOGY(
--            '@ONTOLOGY_STAGE/ontologies/my_ontology.ttl',
--            'turtle',
--            '@ONTOLOGY_STAGE/configs/my_config.yaml',
--            'overwrite'
--        );
--
-- Snowflake Python runtime note: rdflib and PyYAML are available in the
-- Snowflake Anaconda channel. If your account has an external access
-- integration restriction, ensure these packages are allow-listed.
-- =============================================================================

CREATE OR REPLACE PROCEDURE SP_INGEST_ONTOLOGY(
    FILE_PATH    STRING,  -- e.g. '@ONTOLOGY_STAGE/ontologies/cl.ttl'
    FORMAT       STRING,  -- 'turtle' | 'xml' | 'n3' | 'nt' | 'json-ld' | 'auto'
    CONFIG_PATH  STRING,  -- e.g. '@ONTOLOGY_STAGE/configs/my_config.yaml' (or '' for defaults)
    MODE         STRING   -- 'overwrite' | 'append'
)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python', 'rdflib', 'pyyaml', 'pandas')
IMPORTS  = ('@ONTOLOGY_STAGE/packages/rdf_ingest.zip')
HANDLER  = 'run'
COMMENT  = 'Parse an RDF/OWL file on stage into KG_NODE and KG_EDGE via the rdf_ingest package.'
AS
$$
import os
import sys
import json
import tempfile
from pathlib import Path


def _stage_to_local(session, stage_path: str, dest_dir: str) -> str:
    """GET a single file from stage to a local temp dir. Returns local path."""
    result = session.file.get(stage_path, dest_dir)
    if not result:
        raise FileNotFoundError(f"Nothing retrieved from {stage_path}")
    # Snowpark returns rows with a 'file' column of the local filename
    local_name = result[0].file if hasattr(result[0], "file") else result[0][0]
    return str(Path(dest_dir) / Path(local_name).name)


def run(session, file_path: str, format: str, config_path: str, mode: str) -> dict:
    # The IMPORTS zip is extracted into sys.path automatically. Import now.
    from rdf_ingest.config import Config, load_config
    from rdf_ingest.loader import SnowparkLoader
    from rdf_ingest.mapper import map_triples
    from rdf_ingest.parser import parse_source, detect_format

    if mode not in ("overwrite", "append"):
        raise ValueError("MODE must be 'overwrite' or 'append'")

    tmp = tempfile.mkdtemp(prefix="rdf_ingest_")

    # Fetch the ontology file from stage
    local_ontology = _stage_to_local(session, file_path, tmp)

    # Fetch config (optional)
    if config_path and config_path.strip():
        local_config = _stage_to_local(session, config_path, tmp)
        cfg = load_config(local_config)
    else:
        cfg = Config()

    # Resolve format
    fmt = None if (not format or format.lower() == "auto") else format

    # Parse and map
    triples = parse_source(local_ontology, format=fmt)

    # Resolve current database and schema from session
    db = session.get_current_database().strip('"')
    sch = session.get_current_schema().strip('"')

    loader = SnowparkLoader(
        session=session,
        database=db,
        schema=sch,
        chunk_size=cfg.chunk_size,
        mode=mode,
    )
    counts = loader.load(map_triples(triples, cfg, source_hint=file_path))

    return {
        "file": file_path,
        "format": fmt or detect_format(local_ontology),
        "mode": mode,
        "nodes_written": counts.get("nodes", 0),
        "edges_written": counts.get("edges", 0),
    }
$$;

-- Verify installation
SHOW PROCEDURES LIKE 'SP_INGEST_ONTOLOGY';
DESCRIBE PROCEDURE SP_INGEST_ONTOLOGY(STRING, STRING, STRING, STRING);
