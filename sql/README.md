# SQL Scripts

Run the numbered scripts in order. Each is idempotent (safe to re-run).

| # | Script | Purpose |
|---|---|---|
| 01 | `01_setup_environment.sql` | Create database, schema, warehouse, and `@ONTOLOGY_STAGE`. Edit the SQL variables at the top before running. |
| 02 | `02_create_tables.sql` | Create `KG_NODE` and `KG_EDGE` tables. |
| 03 | `03_install_ingest_procedure.sql` | Install `SP_INGEST_ONTOLOGY` (Python stored procedure). Requires the `rdf_ingest.zip` package to be uploaded to `@ONTOLOGY_STAGE/packages/`. |
| 99 | `99_smoke_test.sql` | Post-ingest validation: row counts, type distributions, orphan-edge check. |
| `templates/` | — | Closure table, data product, and cross-product view templates. Populated in a later split; see `templates/README.md`. |

## Deploy from the command line

```bash
# From repo root
./scripts/deploy.sh --connection <your_snowsql_connection>
```

The script zips `src/rdf_ingest/`, `PUT`s it to the stage, and runs scripts 01-03 against the connection you name.

## Deploy manually

```bash
snowsql -c <conn> -f sql/01_setup_environment.sql
snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -f sql/02_create_tables.sql

# Zip and upload the package
(cd src && zip -r ../rdf_ingest.zip rdf_ingest)
snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY \
    -q "PUT file://rdf_ingest.zip @ONTOLOGY_STAGE/packages/ AUTO_COMPRESS=FALSE OVERWRITE=TRUE;"

snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -f sql/03_install_ingest_procedure.sql
```

## Ingest an ontology

```sql
-- Upload your own files first
PUT file:///path/to/my_ontology.ttl  @ONTOLOGY_STAGE/ontologies/ AUTO_COMPRESS=FALSE;
PUT file:///path/to/my_config.yaml   @ONTOLOGY_STAGE/configs/    AUTO_COMPRESS=FALSE;

-- Call the procedure
CALL SP_INGEST_ONTOLOGY(
    '@ONTOLOGY_STAGE/ontologies/my_ontology.ttl',
    'turtle',
    '@ONTOLOGY_STAGE/configs/my_config.yaml',
    'overwrite'
);

-- Verify
!source sql/99_smoke_test.sql
```

## Conventions

- Database, schema, warehouse, and stage names are SQL variables (`SET DATABASE_NAME = '...'`) at the top of `01_setup_environment.sql`. Edit once, there.
- All scripts use `CREATE OR REPLACE` where safe, `IF NOT EXISTS` otherwise.
- The Python stored procedure (`SP_INGEST_ONTOLOGY`) reads files from stage; `rdflib` and `PyYAML` come from Snowflake's Anaconda channel.
- Do **not** commit `.owl`/`.rdf`/`.ttl` files or credentials to this repo (see `.gitignore`).
