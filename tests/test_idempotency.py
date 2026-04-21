"""Idempotency: re-ingesting the same triples must yield identical Node/Edge sets."""
from __future__ import annotations

from rdflib import Graph

from rdf_ingest.config import Config
from rdf_ingest.loader import InMemoryLoader
from rdf_ingest.mapper import map_triples


def _ingest(triples_list, config):
    loader = InMemoryLoader()
    loader.load(map_triples(iter(triples_list), config))
    return loader


def test_idempotent_reingest_produces_identical_ids():
    g = Graph()
    g.parse("tests/fixtures/tiny.ttl", format="turtle")
    triples = list(iter(g))
    config = Config()

    run1 = _ingest(triples, config)
    run2 = _ingest(triples, config)

    node_ids_1 = sorted(n.node_id for n in run1.nodes)
    node_ids_2 = sorted(n.node_id for n in run2.nodes)
    edge_ids_1 = sorted(e.edge_id for e in run1.edges)
    edge_ids_2 = sorted(e.edge_id for e in run2.edges)

    assert node_ids_1 == node_ids_2
    assert edge_ids_1 == edge_ids_2


def test_node_ids_are_deterministic_across_sessions():
    from rdf_ingest.mapper import node_id_for
    # The hash must be stable across Python sessions for re-ingest idempotency.
    # md5("http://example.org/X")
    assert node_id_for("http://example.org/X") == "931822b231863120d37bd7cb578bc5a7"
