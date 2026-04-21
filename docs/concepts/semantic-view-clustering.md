# Semantic View Clustering

Snowflake Semantic Views (the foundation of Cortex Analyst) perform best when their underlying base tables are **clustered on the join keys the view uses**.

## Rules of thumb

- `KG_NODE` clustered on `NODE_ID`.
- `KG_EDGE` clustered on `(EDGE_TYPE, SOURCE_NODE_ID)` -- the common "traverse predicate starting from X" access path.
- Closure tables clustered on `(ANCESTOR_ID, DESCENDANT_ID)` -- "all descendants of X" is the dominant query.
- Data product tables clustered on `NODE_ID`.

## Why this matters for Cortex Analyst

Analyst tends to generate queries that filter on one key and project a wide set of columns. Clustering on the filter key turns the scan into a few micro-partitions instead of a full-table read. At ontology sizes of millions of rows, this is the difference between sub-second and tens of seconds.

## When to revisit

- Your closure table grows past ~10M rows -- re-check clustering depth with `SYSTEM$CLUSTERING_INFORMATION`.
- You add new dominant query shapes -- clustering is a pragmatic choice, not a law.
