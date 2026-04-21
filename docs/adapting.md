# Adapting the scaffold to your data

The repo is useless until you replace its placeholders with your domain. This doc is the step-by-step pattern.

## Mental model

You are building five things on top of the scaffold:

1. A **mapping config** that tells the ingester how to decompose your ontology.
2. An **ingested graph** in `KG_NODE` and `KG_EDGE`.
3. One or more **closure tables** over the predicates you traverse.
4. **Data product tables** linked to the graph by `NODE_ID`.
5. A **semantic view** (and optionally Cortex Search + Agent) exposing it all for natural-language query.

Work in order. Skip any step only if you know exactly why.

## Step 1: Pick and preview your ontology

You need an RDF/OWL/TTL/JSON-LD file. Common sources:

- **OBO Foundry** (bio): Cell Ontology, Gene Ontology, ChEBI, Disease Ontology.
- **Industry standards**: FIBO (finance), SOSA (sensors), GLEIF (legal entities).
- **Enterprise taxonomies**: often exported from PoolParty, TopBraid, or Protege as OWL.

Preview locally before uploading to Snowflake:

```bash
python -m rdf_ingest path/to/your.ttl --stats
```

The output shows total node/edge counts plus the top 20 types and predicates. Use it to calibrate your config.

## Step 2: Write a mapping config

Copy `examples/configs/owl-default.yaml` to `configs/my_domain.yaml` and adjust:

```yaml
namespaces:
  myns: "http://my-domain.example.org/ont#"

label_predicates:
  - "http://www.w3.org/2000/01/rdf-schema#label"
  - "http://www.w3.org/2004/02/skos/core#prefLabel"

# If your ontology has thousands of annotation properties you don't care about:
excluded_predicates:
  - "http://purl.obolibrary.org/obo/IAO_0000115"   # definition (verbose)
  - "http://www.w3.org/2002/07/owl#annotatedTarget"

# If you want short, friendly NODE_TYPE values:
type_to_node_type_mapping:
  "http://my-domain.example.org/ont#Gene": "gene"
  "http://my-domain.example.org/ont#Drug": "drug"

# Filter to just your namespace if the file imports many upstream ontologies:
include_iri_patterns:
  - "^http://my-domain\\.example\\.org/"
```

Dry-run until the output looks right:

```bash
python -m rdf_ingest path/to/your.ttl --config configs/my_domain.yaml --stats
```

## Step 3: Deploy and ingest

```bash
./scripts/deploy.sh --connection <conn>

snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -q "
PUT file://path/to/your.ttl @ONTOLOGY_STAGE/ontologies/ AUTO_COMPRESS=FALSE;
PUT file://configs/my_domain.yaml @ONTOLOGY_STAGE/configs/ AUTO_COMPRESS=FALSE;"

snowsql -c <conn> -d KG_SCAFFOLD -s ONTOLOGY -q "
CALL SP_INGEST_ONTOLOGY(
    '@ONTOLOGY_STAGE/ontologies/your.ttl',
    'turtle',
    '@ONTOLOGY_STAGE/configs/my_domain.yaml',
    'overwrite'
);"
```

Validate row counts against the local `--stats` output -- they should match.

## Step 4: Pick predicates to materialize as closure tables

Not every predicate needs a closure. Good candidates:

- `rdfs:subClassOf` -- the hierarchy for class-based ontologies (almost always).
- `skos:broader` -- for SKOS taxonomies.
- `part_of` / `BFO_0000050` -- for anatomy, supply chains, assemblies.
- `rdfs:subPropertyOf` -- if your queries care about property hierarchy.

Copy `sql/templates/closure_single_predicate.sql` once per predicate. Rename the output table (e.g. `KG_CLASS_CLOSURE`, `KG_PART_CLOSURE`). Use `closure_multi_predicate.sql` if two or more predicates should compose.

Run once. Then decide refresh strategy from `closure_refresh_strategy.sql`:

- Static ontology, batch ingest: Strategy A (full rebuild on a task).
- Continuously updating graph: Strategy B (Dynamic Table, recommended).
- Huge graph + tight freshness: Strategy C (manual MERGE, advanced).

## Step 5: Link your data products

For each domain table you want to expose:

1. Add a `NODE_ID STRING` column.
2. Populate it by joining on the ontology IRI. If your source only has labels, use case-insensitive label matching plus a `NODE_TYPE` filter (see `sql/templates/data_product_template.sql`).
3. Spot-check: `SELECT COUNT(*) FROM <your_table> WHERE NODE_ID IS NULL;` -- non-zero means your source has entities the ontology doesn't cover. Decide case by case whether to extend the ontology or tolerate the gap.

## Step 6: Build cross-product views

For each data product, create a "with ancestors" view from `sql/templates/cross_product_view_template.sql`. This is where the scaffold earns its keep -- queries across the hierarchy become ordinary SQL.

## Step 7: Wire up the semantic view

Copy `semantic_model/template.yaml` to `semantic_model/my_model.yaml`. For each data product:

- Add a logical table block with its columns, dimensions, and metrics.
- Add a relationship from the data product to `nodes` on `NODE_ID`.
- Add a relationship from the data product to your closure table via `descendant_id`.
- Add synonyms -- this matters more than you think.
- Add 5-10 verified queries covering your most common question shapes.

Validate:

```bash
cortex reflect semantic_model/my_model.yaml --target-schema KG_SCAFFOLD.ONTOLOGY
```

Deploy:

```sql
CREATE OR REPLACE SEMANTIC VIEW MY_MODEL
  COPY GRANTS
  USING INLINE YAML $$
<paste contents of my_model.yaml>
$$;
```

## Step 8 (optional): Cortex Search + Agent

Only worth setting up once the semantic view is stable and you've confirmed Analyst can answer your common questions.

- Copy `sql/templates/cortex_search_template.sql`, fill in the service name and warehouse.
- Copy `sql/templates/cortex_agent_template.sql`, fill in references to your semantic view and search service, and write a paragraph description of your domain so the agent knows what it is.

## Common pitfalls

**Huge PROPERTIES column.** If one ontology entity has dozens of annotation properties, your `KG_NODE.PROPERTIES` VARIANT can bloat. Use `excluded_predicates` aggressively; you rarely need `IAO:0000115` (definition) or `oboInOwl:hasExactSynonym` in SQL queries.

**Namespace collisions.** Two IRIs that differ only in trailing slash collide to different NODE_IDs. Audit your source file if ingest row counts look wrong.

**Multi-typed resources interpreted as single type.** `NODE_TYPE` is an ARRAY. When you filter, use `ARRAY_CONTAINS` not `=`. Cortex Analyst needs synonyms on this column so it learns that convention.

**Closure table explodes.** Most likely cause: a near-complete graph (every node related to every node) or uncapped depth. Audit your predicate choice and `<REPLACE_MAX_DEPTH>`.

**Cortex Agent picks the wrong tool.** Usually a description problem. Make the Analyst tool description mention "aggregation" and "filter" explicitly; make the Search description mention "resolve a term" or "entity lookup". Route based on question shape, not semantics.

**Ingest is slow on huge ontologies.** `rdflib` is single-threaded. For multi-million-triple files, split upstream or stream-parse with N-Triples instead of Turtle. The bottleneck is almost never the Snowpark write -- it's rdflib.

## Checklist before calling it done

- [ ] `--stats` output matches ingested row counts in Snowflake.
- [ ] No orphan edges (`sql/99_smoke_test.sql`).
- [ ] Closure table row counts look sane (roughly 3-20x the edge count for typical subClassOf).
- [ ] Data product `NODE_ID IS NULL` count is understood and tolerated.
- [ ] Semantic view validates via `cortex reflect`.
- [ ] Five example questions via Cortex Analyst return the right SQL.
- [ ] Refresh strategy chosen and scheduled.
