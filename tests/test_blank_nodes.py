"""Blank node policy: skolemized IRIs are stable across runs for the same source."""
from __future__ import annotations

from rdflib import BNode, Namespace

from rdf_ingest.config import Config
from rdf_ingest.loader import InMemoryLoader
from rdf_ingest.mapper import map_triples

EX = Namespace("http://example.org/ont#")


def _ingest(triples, config=None, source_hint="file:///src"):
    loader = InMemoryLoader()
    loader.load(map_triples(iter(triples), config or Config(), source_hint=source_hint))
    return loader


def test_skolemized_iri_is_stable_across_runs():
    bn = BNode("b1")
    triples = [(EX.Fido, EX.restriction, bn)]

    run1 = _ingest(list(triples))
    run2 = _ingest(list(triples))

    bn_iris_1 = sorted(n.iri for n in run1.nodes if n.iri.startswith("_:bn/"))
    bn_iris_2 = sorted(n.iri for n in run2.nodes if n.iri.startswith("_:bn/"))
    assert bn_iris_1 == bn_iris_2
    assert len(bn_iris_1) == 1


def test_skolemized_iris_differ_across_source_hints():
    bn = BNode("b1")
    triples = [(EX.Fido, EX.restriction, bn)]

    run_a = _ingest(list(triples), source_hint="file:///a")
    run_b = _ingest(list(triples), source_hint="file:///b")

    iri_a = next(n.iri for n in run_a.nodes if n.iri.startswith("_:bn/"))
    iri_b = next(n.iri for n in run_b.nodes if n.iri.startswith("_:bn/"))
    assert iri_a != iri_b


def test_skip_policy_drops_blank_nodes():
    bn = BNode("b1")
    triples = [(EX.Fido, EX.restriction, bn)]
    loader = _ingest(list(triples), Config(blank_nodes="skip"))
    assert not any(n.iri.startswith("_:bn/") for n in loader.nodes)
    assert not loader.edges
