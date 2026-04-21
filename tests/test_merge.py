"""Merge behaviour: multiple triples about the same IRI produce one merged Node."""
from __future__ import annotations

from rdflib import Literal, Namespace
from rdflib.namespace import RDF, RDFS

from rdf_ingest.config import Config
from rdf_ingest.loader import InMemoryLoader
from rdf_ingest.mapper import map_triples

EX = Namespace("http://example.org/ont#")


def _ingest(triples):
    loader = InMemoryLoader()
    loader.load(map_triples(iter(triples), Config()))
    return loader


def test_properties_union_across_triples_for_same_subject():
    triples = [
        (EX.Fido, EX.legs, Literal(4)),
        (EX.Fido, EX.coat, Literal("brown")),
    ]
    loader = _ingest(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    assert str(EX.legs) in fido.properties
    assert str(EX.coat) in fido.properties


def test_node_types_union_across_triples():
    triples = [
        (EX.Fido, RDF.type, EX.Dog),
        (EX.Fido, RDF.type, EX.Pet),
    ]
    loader = _ingest(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    assert set(fido.node_type) == {str(EX.Dog), str(EX.Pet)}


def test_one_node_emitted_per_iri_regardless_of_triple_count():
    triples = [
        (EX.Fido, RDF.type, EX.Dog),
        (EX.Fido, RDFS.label, Literal("Fido")),
        (EX.Fido, EX.legs, Literal(4)),
        (EX.Fido, EX.owner, Literal("Alice")),
    ]
    loader = _ingest(triples)
    fido_nodes = [n for n in loader.nodes if n.iri == str(EX.Fido)]
    assert len(fido_nodes) == 1
    fido = fido_nodes[0]
    assert fido.label == "Fido"
    assert fido.node_type == (str(EX.Dog),)
    assert str(EX.legs) in fido.properties
    assert str(EX.owner) in fido.properties
