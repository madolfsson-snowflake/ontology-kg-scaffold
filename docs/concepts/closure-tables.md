# Closure Tables and Graph Traversal

A closure table stores every `(descendant, ancestor, hops)` triple reachable via a chosen predicate, precomputed once so runtime graph traversal becomes an equi-join.

## Why

Recursive CTEs are expensive to run on every query. They don't parallelize, Cortex Analyst can't reliably generate them, and Snowflake's cache doesn't help much across different filter values. Precomputing ancestors inverts the cost: pay once at build time, then every hierarchical query is flat SQL.

## How the scaffold builds them

- `sql/templates/closure_single_predicate.sql` -- one predicate
- `sql/templates/closure_multi_predicate.sql` -- composed predicates
- `sql/templates/closure_refresh_strategy.sql` -- three refresh strategies

Every template includes cycle detection (path-array membership) and a depth cap (`<REPLACE_MAX_DEPTH>`, default 50).

## Read more

The full mechanics, worked examples, cost analysis, and refresh trade-offs are in `Detailed Explanation_ Closure Tables and Graph Traversal in Snowflake.pdf` (same folder).
