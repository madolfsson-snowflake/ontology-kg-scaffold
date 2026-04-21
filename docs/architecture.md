# Architecture

How the scaffold composes seven layers into a queryable ontology-driven knowledge graph on Snowflake.

## Layers, bottom up

### 1. Ingestion (`src/rdf_ingest/`)

A Python package wraps `rdflib` and applies a **6-row decision table** to every RDF triple:

| # | Triple pattern | Action |
|---|---|---|
| 1 | `p == rdf:type` | Append to `NODE_TYPE` |
| 2 | `p in label_predicates` and `o` is Literal | Set `LABEL` (priority order) |
| 3 | `p in excluded_predicates` | Skip |
| 4 | `o` is a Literal | Store in `PROPERTIES` JSON |
| 5 | `o` is an IRI and `p` passes filters | Emit Edge, stub target Node |
| 6 | `o` is a Blank Node | Skolemize (stable synthetic IRI) or skip |

Identifiers are `md5(iri)` by default, so re-ingesting the same file is a no-op. The decision table is the contract; it's enshrined in `mapper.py`'s module docstring.

### 2. Storage (`KG_NODE`, `KG_EDGE`)

Two tables, nothing fancy:

- `KG_NODE (NODE_ID, IRI, NODE_TYPE array, LABEL, PROPERTIES variant)`
- `KG_EDGE (EDGE_ID, SOURCE_NODE_ID, TARGET_NODE_ID, EDGE_TYPE, PROPERTIES variant)`

Clustering: `KG_NODE` on `NODE_ID`; `KG_EDGE` on `(EDGE_TYPE, SOURCE_NODE_ID)`. That optimizes the common "traverse this predicate starting from X" scan.

**Why relational not native graph?** Three reasons:

1. Every Snowflake customer already has SQL skills; a graph DB adds a new stack.
2. Closure tables make hierarchical traversal O(1) in SQL, which neutralizes the main performance advantage of a native graph store for typical ontology questions.
3. Keeping data products and the graph in the same warehouse eliminates ETL between systems.

See `docs/concepts/triplestore-comparison-*.pdf` for the long-form argument.

### 3. Closure (`KG_<ENTITY>_CLOSURE`)

Recursive CTE runs **once at build time** over a chosen predicate. Output: every `(descendant, ancestor, hops)` triple, materialized.

Every closure template in this scaffold includes:

- **Cycle detection** via path-array membership check on each recursive step.
- **Depth cap** via `<REPLACE_MAX_DEPTH>`.
- **Shortest-path aggregation** (`MIN(HOPS)`) at the outer query.

Refresh strategies are documented in `sql/templates/closure_refresh_strategy.sql`. Dynamic Tables with `TARGET_LAG = '1 hour'` is the recommended default.

See `docs/concepts/Detailed Explanation_ Closure Tables and Graph Traversal in Snowflake.pdf` for the full mechanics.

### 4. Data products

Your domain tables (customers, transactions, measurements, whatever) get a `NODE_ID STRING` column that references `KG_NODE.NODE_ID`. Populate it by joining on IRI (preferred) or case-insensitive label.

This is the integration seam. Everything you need from the ontology -- hierarchy, synonyms, labels, types -- is reachable via that one FK.

### 5. Cross-product views

Join a data product to a closure table and you get "all data product rows linked to any descendant of an ancestor" in a single equi-join. `sql/templates/cross_product_view_template.sql` has the canonical shape.

This is where the architecture pays off. The same query in a system without a closure table would require a runtime recursive CTE per question -- expensive and fragile for Cortex Analyst to generate.

### 6. Semantic View (`semantic_model/template.yaml`)

A curated map of base tables, dimensions, facts, metrics, and relationships that Cortex Analyst uses to generate SQL from natural language. Include:

- `KG_NODE`, `KG_EDGE`, the closure table(s), and every data product you want exposed.
- Relationships for: edge -> source node, edge -> target node, closure -> descendant, closure -> ancestor, data product -> node.
- Synonyms on every dimension so the LLM knows "category" also means `NODE_TYPE`.
- 5-10 verified queries as few-shot exemplars.

Validate with `cortex reflect semantic_model/template.yaml --target-schema DB.SCHEMA` before deploying.

### 7. Cortex Search + Cortex Agent

- **Cortex Search** indexes `KG_NODE.LABEL` for fuzzy entity resolution. "Find the node for 'kidney epithelial cell'" -> top-k candidate NODE_IDs.
- **Cortex Agent** orchestrates: use Search to resolve vague entity mentions into concrete NODE_IDs, then hand off to Analyst for the structured SQL.

Templates are in `sql/templates/cortex_search_template.sql` and `cortex_agent_template.sql`.

## Data flow end to end

```
OWL file -> PUT @stage
         -> SP_INGEST_ONTOLOGY
            -> rdflib parse
            -> mapper decision table
            -> SnowparkLoader batch write
               -> KG_NODE, KG_EDGE

KG_EDGE  -> closure_single_predicate.sql
         -> KG_<ENTITY>_CLOSURE

Your CSV -> data_product_template.sql
         -> YOUR_DATA_PRODUCT (NODE_ID FK)

Query    -> Cortex Agent
         -> Cortex Search (entity lookup)
         -> Cortex Analyst (semantic view -> SQL)
         -> joins across data product + closure + KG_NODE
```

## Design choices worth knowing

- **md5 for identifiers.** Deterministic, 32 hex chars, no collision risk in practice for this workload. Trade-off: you can't tell at a glance what an ID represents; always join to `KG_NODE.IRI` or `LABEL` for display.
- **Array `NODE_TYPE`, not scalar.** Real ontologies have multi-typed resources. If you need a denormalized primary type, add a computed column.
- **No blank-node elision.** OWL restrictions live on blank nodes; losing them loses meaning. We skolemize to stable synthetic IRIs by default.
- **Cluster keys, not indexes.** Snowflake doesn't have secondary indexes. Clustering on `(EDGE_TYPE, SOURCE_NODE_ID)` is the analogue.
- **Dynamic Tables for closure refresh.** Simpler than hand-maintained incremental MERGE, and Snowflake 8.x supports recursive CTEs inside them.

## Where to read more

- `docs/concepts/Detailed Explanation_ Closure Tables and Graph Traversal in Snowflake.pdf`
- `docs/concepts/triplestore-comparison-*.pdf` (two variants: pharma, supply chain)
- `docs/concepts/Architecture Review - Pharmaceutical Knowledge Graph in Snowflake.pdf`
