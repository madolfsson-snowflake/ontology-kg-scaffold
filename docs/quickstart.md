# Quickstart

Deploy the scaffold end-to-end against a Snowflake account and ingest the in-repo test fixture. ~10 minutes.

## Prerequisites

- Snowflake account with `ACCOUNTADMIN` or equivalent
- `snowsql` installed and a connection configured (`~/.snowsql/config`)
- Python 3.11+

## 1. Install the Python package

```bash
python -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
```

Verify:

```bash
pytest tests/
# 20 passed
python -m rdf_ingest tests/fixtures/tiny.ttl --config tests/fixtures/tiny-config.yaml --stats
# JSON summary: 4 nodes, 2 edges
```

## 2. Deploy the Snowflake scaffold

```bash
./scripts/deploy.sh --connection <your_snowsql_connection>
```

This runs:

1. `sql/01_setup_environment.sql` -- creates `KG_SCAFFOLD` database, `ONTOLOGY` schema, `KG_WH` warehouse, `ONTOLOGY_STAGE`.
2. `sql/02_create_tables.sql` -- creates `KG_NODE` and `KG_EDGE`.
3. Zips and uploads `rdf_ingest.zip` to `@ONTOLOGY_STAGE/packages/`.
4. `sql/03_install_ingest_procedure.sql` -- installs `SP_INGEST_ONTOLOGY`.

If you want to use different names, edit the SQL variables at the top of `sql/01_setup_environment.sql` or pass them as environment variables to `deploy.sh`:

```bash
DATABASE=MY_DB SCHEMA=MY_SCHEMA ./scripts/deploy.sh -c mydev
```

## 3. Upload the test fixture

```bash
snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -q "
PUT file://tests/fixtures/tiny.ttl @ONTOLOGY_STAGE/ontologies/ AUTO_COMPRESS=FALSE OVERWRITE=TRUE;
PUT file://tests/fixtures/tiny-config.yaml @ONTOLOGY_STAGE/configs/ AUTO_COMPRESS=FALSE OVERWRITE=TRUE;
LIST @ONTOLOGY_STAGE;"
```

## 4. Ingest

```sql
CALL SP_INGEST_ONTOLOGY(
    '@ONTOLOGY_STAGE/ontologies/tiny.ttl',
    'turtle',
    '@ONTOLOGY_STAGE/configs/tiny-config.yaml',
    'overwrite'
);
```

Expected return value:

```json
{
  "file": "@ONTOLOGY_STAGE/ontologies/tiny.ttl",
  "format": "turtle",
  "mode": "overwrite",
  "nodes_written": 4,
  "edges_written": 2
}
```

## 5. Verify

```bash
snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -f sql/99_smoke_test.sql
```

You should see:

- `KG_NODE`: 4 rows
- `KG_EDGE`: 2 rows
- Two `subClassOf` edges
- `ORPHAN_EDGES = 0`

## 6. Build a closure table

Copy `sql/templates/closure_single_predicate.sql`, replace placeholders:

- `<REPLACE_ENTITY>` -> `CLASS`
- `<REPLACE_EDGE_TYPE>` -> `http://www.w3.org/2000/01/rdf-schema#subClassOf`
- `<REPLACE_MAX_DEPTH>` -> `50`

Run it. The resulting `KG_CLASS_CLOSURE` will have rows like:

| DESCENDANT (Dog) | ANCESTOR (Mammal) | HOPS | 1 |
| DESCENDANT (Dog) | ANCESTOR (Animal) | HOPS | 2 |
| DESCENDANT (Mammal) | ANCESTOR (Animal) | HOPS | 1 |

## 7. Query

```sql
-- Find every descendant of "Animal"
SELECT d.LABEL AS DESCENDANT, c.HOPS
FROM KG_CLASS_CLOSURE c
JOIN KG_NODE d ON d.NODE_ID = c.DESCENDANT_ID
JOIN KG_NODE a ON a.NODE_ID = c.ANCESTOR_ID
WHERE a.LABEL = 'Animal'
ORDER BY c.HOPS, d.LABEL;
```

Expected:

| DESCENDANT | HOPS |
|---|---|
| Mammal | 1 |
| Dog | 2 |

(Only 2 because the fixture only defines Mammal and Dog in the chain.)

## Next steps

- Swap the tiny fixture for your own ontology.
- Link your own data product using `sql/templates/data_product_template.sql`.
- Build a semantic view from `semantic_model/template.yaml` and validate with `cortex reflect`.
- Read [`docs/adapting.md`](adapting.md) for the full pattern applied to your domain.
