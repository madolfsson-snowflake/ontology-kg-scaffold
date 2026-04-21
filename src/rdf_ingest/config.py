"""Configuration schema for RDF ingestion.

The Config object governs how triples are decomposed into Nodes and Edges.
Load a YAML file with `load_config(path)`, or construct directly.

See examples/configs/owl-default.yaml for a ready-to-use starting point.
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Literal

import yaml

# Standard namespaces used in decomposition defaults.
RDF_TYPE = "http://www.w3.org/1999/02/22-rdf-syntax-ns#type"
RDFS_LABEL = "http://www.w3.org/2000/01/rdf-schema#label"
SKOS_PREF_LABEL = "http://www.w3.org/2004/02/skos/core#prefLabel"


@dataclass
class Config:
    """RDF ingestion configuration.

    Attributes:
        namespaces: Optional prefix -> IRI map used for curie rendering on output.
            (Decomposition itself uses full IRIs.)
        label_predicates: Ordered priority list. First literal found on a subject
            using any of these predicates becomes the node LABEL.
        included_predicates: Optional allow-list. If non-empty, only predicates in
            this set produce edges. Applied before exclude list.
        excluded_predicates: Deny-list. Always wins over include.
        type_to_node_type_mapping: Optional rename table for rdf:type IRIs
            (e.g. map 'http://.../Gene' -> 'gene').
        include_iri_patterns: Regex list; if non-empty, subject IRI must match at
            least one to be emitted. Applied to subjects and edge targets.
        exclude_iri_patterns: Regex list; any match causes the subject to be skipped.
        node_id_strategy: 'hash' (md5 of IRI, default) or 'sequence' (caller-managed).
        blank_nodes: 'skolemize' (stable synthetic IRIs) or 'skip' (drop).
        on_conflict: 'merge' (default), 'overwrite', or 'error' when the same IRI
            is described multiple times.
        primary_type_priority: Optional list for picking a single denormalized
            primary type when a node has multiple rdf:type values.
        chunk_size: Batch size for loader writes.
    """

    namespaces: dict[str, str] = field(default_factory=dict)
    label_predicates: list[str] = field(default_factory=lambda: [RDFS_LABEL, SKOS_PREF_LABEL])
    included_predicates: list[str] = field(default_factory=list)
    excluded_predicates: list[str] = field(default_factory=list)
    type_to_node_type_mapping: dict[str, str] = field(default_factory=dict)
    include_iri_patterns: list[str] = field(default_factory=list)
    exclude_iri_patterns: list[str] = field(default_factory=list)
    node_id_strategy: Literal["hash", "sequence"] = "hash"
    blank_nodes: Literal["skolemize", "skip"] = "skolemize"
    on_conflict: Literal["merge", "overwrite", "error"] = "merge"
    primary_type_priority: list[str] = field(default_factory=list)
    chunk_size: int = 10_000

    # --- derived helpers ---

    def iri_matches_include(self, iri: str) -> bool:
        if not self.include_iri_patterns:
            return True
        return any(re.search(p, iri) for p in self.include_iri_patterns)

    def iri_matches_exclude(self, iri: str) -> bool:
        if not self.exclude_iri_patterns:
            return False
        return any(re.search(p, iri) for p in self.exclude_iri_patterns)

    def should_include_iri(self, iri: str) -> bool:
        return self.iri_matches_include(iri) and not self.iri_matches_exclude(iri)

    def is_label_predicate(self, pred: str) -> bool:
        return pred in self.label_predicates

    def label_priority(self, pred: str) -> int:
        """Return priority rank (lower = higher priority). Unknown preds return high sentinel."""
        try:
            return self.label_predicates.index(pred)
        except ValueError:
            return 10_000

    def predicate_emits_edge(self, pred: str) -> bool:
        if pred in self.excluded_predicates:
            return False
        if self.included_predicates and pred not in self.included_predicates:
            return False
        return True


def load_config(path: str | Path) -> Config:
    """Load a YAML config file into a Config object."""
    with open(path, "r", encoding="utf-8") as f:
        data = yaml.safe_load(f) or {}
    # Only pass known fields; ignore extras so users can comment freely.
    known = set(Config.__dataclass_fields__.keys())
    filtered = {k: v for k, v in data.items() if k in known}
    return Config(**filtered)
