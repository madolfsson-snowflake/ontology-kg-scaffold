"""Data models matching the Snowflake KG_NODE and KG_EDGE schema exactly.

These are the normalized records produced by the mapper and consumed by any
Loader implementation. Field names and types match the SQL columns in
sql/02_create_tables.sql so that loading is a direct insert.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any


@dataclass(frozen=True)
class Node:
    """A KG_NODE row.

    Attributes:
        node_id: Deterministic identifier derived from IRI (default: md5 hex).
        iri: The full IRI (or skolemized blank-node IRI).
        node_type: One or more rdf:type values. Multi-typed resources keep all.
        label: Preferred human label, picked from config.label_predicates in priority order.
        properties: Literal-valued triples stored as predicate_iri -> {value, datatype, lang}.
    """

    node_id: str
    iri: str
    node_type: tuple[str, ...] = field(default_factory=tuple)
    label: str | None = None
    properties: dict[str, Any] = field(default_factory=dict)

    def merge(self, other: Node) -> Node:
        """Merge another Node describing the same IRI.

        Rules:
        - node_type: union
        - label: prefer existing non-null, else other's
        - properties: union (later values win on key collision, but typically
          the same key has the same value because triples are idempotent)
        """
        if other.node_id != self.node_id:
            raise ValueError(f"Cannot merge nodes with different ids: {self.node_id} vs {other.node_id}")
        merged_types = tuple(dict.fromkeys([*self.node_type, *other.node_type]))  # preserve order, dedup
        merged_label = self.label if self.label else other.label
        merged_props = {**other.properties, **self.properties}  # self wins on conflict
        return Node(
            node_id=self.node_id,
            iri=self.iri,
            node_type=merged_types,
            label=merged_label,
            properties=merged_props,
        )


@dataclass(frozen=True)
class Edge:
    """A KG_EDGE row.

    Attributes:
        edge_id: md5(source || predicate || target), deterministic for dedup.
        source_node_id: NODE_ID of subject.
        target_node_id: NODE_ID of object (an IRI, not a literal).
        edge_type: The predicate IRI (or curie if namespaces were applied).
        properties: Reserved for edge-level metadata (RDF reification, weights, etc.).
    """

    edge_id: str
    source_node_id: str
    target_node_id: str
    edge_type: str
    properties: dict[str, Any] = field(default_factory=dict)
