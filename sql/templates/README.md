# SQL Templates

Placeholder SQL for the four layers that sit on top of `KG_NODE` / `KG_EDGE`.
Replace every `<REPLACE_...>` marker with values that fit your domain, then run.

## The mental model

```
                  Cortex Agent
                   /       \
           Analyst          Search
           (structured)     (fuzzy)
                \           /
              Semantic View
                    |
    +---------------+---------------+
    |               |               |
Data products  Cross-product   Closure tables
(NODE_ID FK)      views         (precomputed
    |           (join on         ancestor paths)
    |           descendant)            |
    +---------------+---------------+
                    |
                KG_NODE / KG_EDGE
                    |
            SP_INGEST_ONTOLOGY
                    |
                OWL / RDF / TTL
```

Build upward: ingest → closure tables → data products → cross-product views → semantic view → search + agent.

## Template decision tree

| You want to... | Use |
|---|---|
| Link your own data to ontology entities | `data_product_template.sql` |
| Precompute ancestors for one predicate (e.g. `subClassOf`) | `closure_single_predicate.sql` |
| Precompute ancestors over a set of composed predicates (`subClassOf` + `part_of`) | `closure_multi_predicate.sql` |
| Keep closures up to date as edges change | `closure_refresh_strategy.sql` (pick A, B, or C) |
| Query data rolled up by any ancestor level | `cross_product_view_template.sql` |
| Fuzzy lookup of entities by natural-language term | `cortex_search_template.sql` |
| Natural-language SQL over the whole model | `../../semantic_model/template.yaml` |
| Tool-orchestrated multi-turn querying | `cortex_agent_template.sql` |

## Worked example: a 5-node closure

Hand-compute to build intuition before touching real data. Given these edges (all `subClassOf`):

```
Dog        --subClassOf--> Mammal
Mammal     --subClassOf--> Animal
Cat        --subClassOf--> Mammal
Fish       --subClassOf--> Animal
Goldfish   --subClassOf--> Fish
```

Running `closure_single_predicate.sql` with `<REPLACE_EDGE_TYPE> = 'subClassOf'`, `<REPLACE_MAX_DEPTH> = 50` produces:

| DESCENDANT | ANCESTOR | HOPS |
|---|---|---|
| Dog | Mammal | 1 |
| Dog | Animal | 2 |
| Mammal | Animal | 1 |
| Cat | Mammal | 1 |
| Cat | Animal | 2 |
| Fish | Animal | 1 |
| Goldfish | Fish | 1 |
| Goldfish | Animal | 2 |

A query for "all descendants of Animal" is now a single `WHERE ancestor_id = (animal's node_id)` — no recursion.

## Why closure tables are the key

Without a closure table, every hierarchical query needs a recursive CTE at query time. That:

- **Breaks Cortex Analyst.** The LLM rarely generates safe recursive CTEs; semantic views don't expose them well.
- **Can't parallelize.** Recursive CTEs in Snowflake run serially by design.
- **Doesn't cache well.** Every filter value recomputes.

Closure tables invert this: pay the recursion cost once at build time, then every ancestor lookup is a flat equi-join that the query planner handles optimally.

## Cycle and depth protection

Every closure template in this folder includes:

- **Cycle detection** via a path array (`ARRAY_CONTAINS` check on each recursive step). Real ontologies have cycles (OWL `equivalentClass`, sloppy authoring). Unprotected CTEs either error or silently produce wrong output.
- **Depth limit** (`<REPLACE_MAX_DEPTH>`, default 50). Even acyclic graphs can have pathological depth. Pick a value slightly above your ontology's natural max depth.

## Expected size ballparks

| Ontology size (edges) | Closure size | Build time (XS wh) |
|---|---|---|
| ~10K | 30-100K | seconds |
| ~100K | 500K-2M | tens of seconds |
| ~1M | 5M-20M | single-digit minutes |

If your closure explodes past these ranges, check for near-complete graphs (where most nodes are related to most nodes) or uncapped depth.
