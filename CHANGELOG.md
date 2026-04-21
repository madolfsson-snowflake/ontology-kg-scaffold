# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Initial scaffold structure (`src/`, `sql/`, `semantic_model/`, `tests/`, `docs/`, `examples/`)
- Apache-2.0 LICENSE
- Reference PDFs under `docs/concepts/` covering closure tables, triplestore comparisons, and architecture review
- `rdf_ingest` Python package: generic RDF/OWL/TTL decomposer applying a 6-row triple decision table to emit `KG_NODE` and `KG_EDGE` rows with deterministic md5-based identifiers
- CLI: `python -m rdf_ingest <file> [--config <yaml>] [--dry-run] [--stats] [--show N]`
- Loaders: `InMemoryLoader` (for tests) and `SnowparkLoader` (batched writes to Snowflake)
- Full pytest suite with decision-table, idempotency, merge, and blank-node coverage
- `tests/fixtures/tiny.ttl` -- minimal Animal/Mammal/Dog fixture for end-to-end demos
- `sql/01-03` deployment scripts: environment setup, `KG_NODE`/`KG_EDGE` tables, and `SP_INGEST_ONTOLOGY` Snowpark Python stored procedure
- `sql/99_smoke_test.sql` -- post-deploy validation queries
- `scripts/deploy.sh` -- zips package, PUTs to stage, installs SP
- SQL templates: `data_product_template.sql`, `closure_single_predicate.sql`, `closure_multi_predicate.sql`, `closure_refresh_strategy.sql`, `cross_product_view_template.sql`
- Cortex templates: `cortex_search_template.sql`, `cortex_agent_template.sql`
- Semantic View template: `semantic_model/template.yaml`
- Example configs: `examples/configs/owl-default.yaml`, `examples/configs/skos-taxonomy.yaml`
- Public docs: rewritten `README.md`, `CONTRIBUTING.md`, `docs/architecture.md`, `docs/quickstart.md`, `docs/adapting.md`
- Concept stubs: `docs/concepts/closure-tables.md`, `docs/concepts/triplestore-vs-relational.md`, `docs/concepts/semantic-view-clustering.md`

### Design decisions
- Cycle-safe closure tables via path-array `ARRAY_CONTAINS` membership check
- Depth-cap guardrail (`<REPLACE_MAX_DEPTH>`, default 50) on all recursive CTEs
- Deterministic md5 node/edge identifiers for idempotent re-ingest
- Blank-node skolemization using source file URI hint for cross-run stability
- Two-pass mapper algorithm: accumulate node state + edge candidates, then emit merged nodes before deduped edges
