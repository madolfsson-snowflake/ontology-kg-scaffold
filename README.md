# Ontology Knowledge Graph Scaffold for Snowflake

A reusable scaffold and code reference for building RDF/ontology-driven knowledge graphs inside Snowflake. Bring your own ontology and data; the scaffold provides the patterns, a Python ingestion library, and SQL templates you compose into your own solution.

This is **not** a turnkey product. It is a set of well-documented, runnable pieces that you clone, adapt, and deploy against your own Snowflake account.

## What you get

| Layer | What's in the repo |
|---|---|
| **Ingestion** | `src/rdf_ingest/` -- generic Python package that parses RDF/OWL/TTL and decomposes triples into `KG_NODE` and `KG_EDGE` rows. |
| **Storage** | `sql/01-03_*.sql` -- database, schema, stage, tables, and Snowpark stored procedure. |
| **Closure** | `sql/templates/closure_*.sql` -- precomputed transitive-ancestor tables with cycle detection and depth limits. |
| **Data products** | `sql/templates/data_product_template.sql` -- link any domain table to the graph via `NODE_ID` FK. |
| **Semantic + AI** | `semantic_model/template.yaml`, `sql/templates/cortex_*.sql` -- Cortex Analyst, Search, and Agent templates. |
| **Docs** | `docs/` -- architecture, quickstart, adaptation guide, and reference PDFs. |

## Architecture

```
              Cortex Agent (orchestrates)
                   /          \
        Cortex Analyst     Cortex Search
        (NL -> SQL)        (fuzzy lookup)
                 \          /
              Semantic View
                     |
  Cross-product  <-  Closure tables
  views              (precomputed graph traversal)
         \          /
       Data products   (NODE_ID FK)
                     |
              KG_NODE / KG_EDGE
                     |
        SP_INGEST_ONTOLOGY  (Snowpark Python)
                     |
                  rdf_ingest package
                     |
             OWL / RDF / TTL file on stage
```

## Quickstart

```bash
# 1. Install the Python package
pip install -e .

# 2. Deploy the Snowflake scaffold
./scripts/deploy.sh --connection <your_snowsql_connection>

# 3. Upload your ontology and (optional) config
snowsql -c <conn> -q "PUT file:///path/to/your.ttl @ONTOLOGY_STAGE/ontologies/ AUTO_COMPRESS=FALSE;"

# 4. Ingest
snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -q "
  CALL SP_INGEST_ONTOLOGY(
      '@ONTOLOGY_STAGE/ontologies/your.ttl',
      'turtle',
      '',
      'overwrite'
  );"

# 5. Verify
snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -f sql/99_smoke_test.sql
```

See [`docs/quickstart.md`](docs/quickstart.md) for a full walkthrough with the in-repo test fixture.

## Adapting to your domain

The whole point of this repo is that you swap in your own ontology and data. Start here:

1. **Pick your ontology** (OWL/RDF/TTL). Any standard format works.
2. **Write a mapping config** based on `examples/configs/owl-default.yaml`.
3. **Ingest** with `SP_INGEST_ONTOLOGY`.
4. **Build closure tables** over the predicates you traverse (usually `rdfs:subClassOf`). Use `sql/templates/closure_single_predicate.sql`.
5. **Link your data products** to `KG_NODE` via `NODE_ID`. Use `sql/templates/data_product_template.sql`.
6. **Wire up the semantic view and (optionally) Cortex Search + Agent**.

The full step-by-step walkthrough is in [`docs/adapting.md`](docs/adapting.md).

## Non-goals

- **Not a native graph database.** We store nodes and edges in relational tables and precompute traversals. That's fast for hierarchical queries and trivial to query from SQL, but not the right tool for every graph algorithm.
- **Not a SPARQL engine.** The Python layer uses `rdflib` to parse but doesn't expose SPARQL query semantics.
- **Not a complete ontology reasoner.** No inferencing, no OWL RL, no SHACL validation. Bring a tool like Protege or ROBOT upstream if you need those.
- **Not a domain solution.** No bundled ontologies or demo datasets -- you bring everything.

## Project layout

```
.
├── README.md                 (this file)
├── LICENSE                   (Apache-2.0)
├── CHANGELOG.md
├── pyproject.toml
├── src/rdf_ingest/           # Python package
├── tests/                    # pytest suite, no network dependencies
├── sql/                      # numbered deployment scripts
│   └── templates/            # closure, data product, cross-product, Cortex templates
├── semantic_model/           # Cortex Analyst semantic view template
├── examples/configs/         # sample mapping configs
├── scripts/                  # deploy.sh
└── docs/
    ├── architecture.md
    ├── quickstart.md
    ├── adapting.md
    └── concepts/             # reference PDFs (closure tables, triplestore comparison, etc.)
```

## Requirements

- Snowflake Enterprise Edition or higher (Cortex features require it)
- Python 3.11+ for the ingestion package
- `snowsql` or Snow CLI for deployment
- An IDE or text editor -- you will be editing YAML and SQL templates

## Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for development setup and coding conventions.

## License

Apache-2.0 -- see [`LICENSE`](LICENSE).
