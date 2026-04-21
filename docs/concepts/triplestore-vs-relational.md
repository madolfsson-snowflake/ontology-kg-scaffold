# Triplestore vs Relational Knowledge Graph

This scaffold stores RDF triples in a relational node/edge schema on Snowflake instead of in a native triplestore (like GraphDB, Stardog, or Blazegraph). The choice is deliberate.

## When relational wins (this scaffold's sweet spot)

- Your questions are mostly **structured and hierarchical**: "how many X in subtree Y", "all data linked to any descendant of Z".
- You already have data products in Snowflake. Colocating the graph avoids ETL.
- You want **Cortex Analyst** (text-to-SQL) to query across the graph and your data products in one semantic model.
- Your SQL-fluent users vastly outnumber your SPARQL-fluent ones.

## When a native triplestore wins

- You need **OWL reasoning** (inferencing, classification, property chains).
- Your queries are **pattern-matching over arbitrary paths** -- "all 3-hop paths between A and B", graph isomorphism.
- You need **SPARQL SERVICE federation** across multiple ontology endpoints.

## The trade

Relational + closure tables gives you ~90% of the common ontology query patterns at a fraction of the operational overhead, with SQL-native access. You lose inferencing and arbitrary-path pattern matching.

## Read more

Two long-form PDFs in this folder cover the trade in detail:

- `triplestore-comparison-pharma.pdf`
- `triplestore-comparison-supply-chain.pdf`
