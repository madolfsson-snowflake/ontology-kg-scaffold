"""RDF triple → Node/Edge decomposition.

=============================================================================
  DECOMPOSITION DECISION TABLE
=============================================================================

For every RDF triple (s, p, o), the mapper applies these rules IN ORDER.
The first rule that matches wins. This table is the contract of the library;
the rest of mapper.py is mechanical implementation of the table.

  #  Triple pattern                                  Action
  -  ----------------------------------------------  --------------------------------
  1  p == rdf:type                                   Append o to NODE_TYPE list on s
  2  p in config.label_predicates AND o is Literal   Set LABEL on s (priority order)
  3  p in config.excluded_predicates                 Skip the triple entirely
  4  o is a Literal                                  Store on s.PROPERTIES[p] =
                                                       {value, datatype, lang}
  5  o is an IRI AND p passes include filters        Emit Edge(s, p, o); ensure
                                                       target node o exists (stub)
  6  o is a BlankNode                                Skolemize (stable synthetic IRI)
                                                       or skip, per config.blank_nodes

Identity rules (see config.py for knobs):
  * NODE_ID = md5(iri) by default -> deterministic, idempotent re-ingest
  * EDGE_ID = md5(source || predicate || target) -> duplicate edges dedupe
  * Multi-typed resources: every rdf:type value is kept; `primary_type_priority`
    selects the denormalized single value if needed
  * Merging: two triples describing the same IRI produce one Node whose
    PROPERTIES and NODE_TYPE are unioned (on_conflict = 'merge', default)

=============================================================================
"""
from __future__ import annotations

import hashlib
from typing import Iterable, Iterator

from rdflib import BNode, Literal, URIRef

from rdf_ingest.config import RDF_TYPE, Config
from rdf_ingest.models import Edge, Node
from rdf_ingest.parser import Triple


# --- identity helpers --------------------------------------------------------

def _md5_hex(value: str) -> str:
    return hashlib.md5(value.encode("utf-8")).hexdigest()


def node_id_for(iri: str) -> str:
    """Deterministic NODE_ID from an IRI (md5 hex)."""
    return _md5_hex(iri)


def edge_id_for(source_iri: str, predicate: str, target_iri: str) -> str:
    """Deterministic EDGE_ID so repeat edges dedupe."""
    return _md5_hex(f"{source_iri}|{predicate}|{target_iri}")


def skolemize_bnode(bnode: BNode, source_hint: str) -> str:
    """Return a stable synthetic IRI for a blank node.

    source_hint is typically the file URI so that the same input produces the
    same skolemized IRI across runs, but different files don't collide.
    """
    return f"_:bn/{source_hint}/{bnode}"


# --- main entry --------------------------------------------------------------

def map_triples(
    triples: Iterable[Triple],
    config: Config,
    source_hint: str = "source",
) -> Iterator[Node | Edge]:
    """Decompose an RDF triple stream into Nodes and Edges.

    Yields Node objects first (one per unique subject/target IRI encountered,
    with properties and types merged across all triples), then Edge objects.

    Two-pass design:
      Pass 1: accumulate node state (types, label, properties) AND collect
              (source, predicate, target) edge candidates.
      Pass 2: emit merged Nodes, then emit deduped Edges that pass filters.
    """
    nodes: dict[str, Node] = {}
    edge_candidates: list[tuple[str, str, str, str]] = []  # (source_iri, pred, target_iri, edge_id)
    seen_edges: set[str] = set()

    # Track best label per subject so priority wins across multiple label predicates.
    best_label_priority: dict[str, int] = {}

    def _iri_of(term) -> str | None:
        """Convert an rdflib term to a canonical IRI string, honoring blank-node policy."""
        if isinstance(term, URIRef):
            return str(term)
        if isinstance(term, BNode):
            if config.blank_nodes == "skip":
                return None
            return skolemize_bnode(term, source_hint)
        return None  # Literals have no IRI

    def _get_or_stub(iri: str) -> Node:
        if iri not in nodes:
            nodes[iri] = Node(node_id=node_id_for(iri), iri=iri)
        return nodes[iri]

    # -------- Pass 1: walk triples, apply decision table --------
    for s, p, o in triples:
        s_iri = _iri_of(s)
        if s_iri is None:
            continue
        if not config.should_include_iri(s_iri):
            continue

        # Every subject gets a stub node so that IRI-only-as-subject still produces a row.
        _get_or_stub(s_iri)

        pred = str(p)

        # Rule 3: hard exclude on predicate (applies uniformly)
        if pred in config.excluded_predicates:
            continue

        # Rule 1: rdf:type -> append to NODE_TYPE
        if pred == RDF_TYPE and isinstance(o, URIRef):
            type_iri = str(o)
            type_value = config.type_to_node_type_mapping.get(type_iri, type_iri)
            node = _get_or_stub(s_iri)
            if type_value not in node.node_type:
                nodes[s_iri] = Node(
                    node_id=node.node_id,
                    iri=node.iri,
                    node_type=(*node.node_type, type_value),
                    label=node.label,
                    properties=node.properties,
                )
            continue

        # Rule 2: label predicate on a literal -> set LABEL by priority
        if config.is_label_predicate(pred) and isinstance(o, Literal):
            priority = config.label_priority(pred)
            prev = best_label_priority.get(s_iri, 10_000)
            if priority < prev:
                node = _get_or_stub(s_iri)
                nodes[s_iri] = Node(
                    node_id=node.node_id,
                    iri=node.iri,
                    node_type=node.node_type,
                    label=str(o),
                    properties=node.properties,
                )
                best_label_priority[s_iri] = priority
            # Labels also go into PROPERTIES for completeness (rule 4 semantics)
            # Fall through to rule 4 intentionally.

        # Rule 4: literal object -> property on subject
        if isinstance(o, Literal):
            node = _get_or_stub(s_iri)
            props = dict(node.properties)
            props.setdefault(pred, []).append(
                {
                    "value": str(o),
                    "datatype": str(o.datatype) if o.datatype else None,
                    "lang": o.language,
                }
            )
            nodes[s_iri] = Node(
                node_id=node.node_id,
                iri=node.iri,
                node_type=node.node_type,
                label=node.label,
                properties=props,
            )
            continue

        # Rule 5/6: IRI or blank-node object -> edge, ensure target stub exists
        o_iri = _iri_of(o)
        if o_iri is None:
            continue
        if not config.should_include_iri(o_iri):
            continue
        if not config.predicate_emits_edge(pred):
            continue

        # Ensure target stub node so every edge endpoint has a row
        _get_or_stub(o_iri)

        eid = edge_id_for(s_iri, pred, o_iri)
        if eid in seen_edges:
            continue
        seen_edges.add(eid)
        edge_candidates.append((s_iri, pred, o_iri, eid))

    # -------- Pass 2: emit Nodes then Edges --------
    for node in nodes.values():
        yield node

    for source_iri, pred, target_iri, eid in edge_candidates:
        yield Edge(
            edge_id=eid,
            source_node_id=node_id_for(source_iri),
            target_node_id=node_id_for(target_iri),
            edge_type=pred,
        )
