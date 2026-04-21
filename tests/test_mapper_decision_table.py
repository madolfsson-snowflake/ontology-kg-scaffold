"""Decomposition decision table tests — one per row of mapper.py's contract.

Each test constructs the smallest possible triple set that exercises exactly
one decision-table rule and asserts the exact Node/Edge output.
"""
from __future__ import annotations

from rdflib import BNode, Graph, Literal, Namespace, URIRef
from rdflib.namespace import RDF, RDFS

from rdf_ingest.config import Config
from rdf_ingest.loader import InMemoryLoader
from rdf_ingest.mapper import map_triples
from rdf_ingest.models import Edge, Node

EX = Namespace("http://example.org/ont#")


def _load(triples, config=None):
    config = config or Config()
    loader = InMemoryLoader()
    loader.load(map_triples(iter(triples), config))
    return loader


# --- Rule 1: rdf:type -> NODE_TYPE -------------------------------------------

def test_rule1_single_type_becomes_node_type():
    triples = [(EX.Fido, RDF.type, EX.Dog)]
    loader = _load(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    assert fido.node_type == (str(EX.Dog),)


def test_rule1_multi_typed_resource_keeps_all_types():
    triples = [
        (EX.Fido, RDF.type, EX.Dog),
        (EX.Fido, RDF.type, EX.Mammal),
    ]
    loader = _load(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    assert set(fido.node_type) == {str(EX.Dog), str(EX.Mammal)}


# --- Rule 2: label predicate on literal -> LABEL with priority ----------------

def test_rule2_label_set_from_rdfs_label():
    triples = [(EX.Fido, RDFS.label, Literal("Fido"))]
    loader = _load(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    assert fido.label == "Fido"


def test_rule2_label_priority_respected():
    skos_pref = URIRef("http://www.w3.org/2004/02/skos/core#prefLabel")
    rdfs_label = URIRef(str(RDFS.label))
    # rdfs:label has higher priority (index 0) than skos:prefLabel (index 1) in default config.
    triples_rdfs_first = [
        (EX.Fido, rdfs_label, Literal("Fido-rdfs")),
        (EX.Fido, skos_pref, Literal("Fido-skos")),
    ]
    triples_skos_first = [
        (EX.Fido, skos_pref, Literal("Fido-skos")),
        (EX.Fido, rdfs_label, Literal("Fido-rdfs")),
    ]
    for triples in (triples_rdfs_first, triples_skos_first):
        loader = _load(triples)
        fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
        assert fido.label == "Fido-rdfs"  # higher priority wins regardless of triple order


# --- Rule 3: excluded predicate -> skip entirely ------------------------------

def test_rule3_excluded_predicate_produces_no_edge_or_property():
    config = Config(excluded_predicates=[str(EX.hates)])
    triples = [(EX.Fido, EX.hates, EX.Cat)]
    loader = _load(triples, config)
    # No edge should be produced. We may still have a stub Node for Fido (from
    # subject presence), but Cat should not appear.
    assert not loader.edges
    iris = {n.iri for n in loader.nodes}
    assert str(EX.Cat) not in iris


# --- Rule 4: literal object -> PROPERTIES on subject --------------------------

def test_rule4_literal_object_stored_in_properties():
    triples = [(EX.Fido, EX.legs, Literal(4))]
    loader = _load(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    assert str(EX.legs) in fido.properties
    assert fido.properties[str(EX.legs)][0]["value"] == "4"


def test_rule4_literal_with_language_captured():
    triples = [(EX.Fido, RDFS.label, Literal("Fido", lang="en"))]
    loader = _load(triples)
    fido = next(n for n in loader.nodes if n.iri == str(EX.Fido))
    prop = fido.properties[str(RDFS.label)][0]
    assert prop["value"] == "Fido"
    assert prop["lang"] == "en"


# --- Rule 5: IRI object + included predicate -> Edge --------------------------

def test_rule5_iri_object_emits_edge_and_ensures_target_stub():
    triples = [(EX.Dog, RDFS.subClassOf, EX.Mammal)]
    loader = _load(triples)
    iris = {n.iri for n in loader.nodes}
    assert str(EX.Dog) in iris
    assert str(EX.Mammal) in iris  # target stub auto-created
    assert len(loader.edges) == 1
    edge = loader.edges[0]
    assert edge.edge_type == str(RDFS.subClassOf)


def test_rule5_edge_dedup_on_repeat_triple():
    triples = [
        (EX.Dog, RDFS.subClassOf, EX.Mammal),
        (EX.Dog, RDFS.subClassOf, EX.Mammal),
    ]
    loader = _load(triples)
    assert len(loader.edges) == 1


# --- Rule 6: blank node policy ------------------------------------------------

def test_rule6_blank_node_skolemized_by_default():
    bn = BNode("b1")
    triples = [(EX.Fido, EX.restriction, bn)]
    loader = _load(triples)
    iris = {n.iri for n in loader.nodes}
    assert any(iri.startswith("_:bn/") for iri in iris)


def test_rule6_blank_node_skipped_when_configured():
    config = Config(blank_nodes="skip")
    bn = BNode("b1")
    triples = [(EX.Fido, EX.restriction, bn)]
    loader = _load(triples, config)
    # No edge to a blank node, and no stub created
    assert not loader.edges
    assert not any(n.iri.startswith("_:bn/") for n in loader.nodes)


# --- Roundtrip with real TTL fixture ------------------------------------------

def test_roundtrip_tiny_fixture_produces_expected_counts():
    g = Graph()
    g.parse("tests/fixtures/tiny.ttl", format="turtle")
    loader = _load(list(iter(g)))
    # 4 distinct subjects in the TTL + 1 external target (rdfs:Class appears as type, Animal is target)
    # Expected node count: Animal, Mammal, Dog, Fido, rdfs:Class = 5
    iris = {n.iri for n in loader.nodes}
    assert str(EX.Animal) in iris
    assert str(EX.Mammal) in iris
    assert str(EX.Dog) in iris
    assert str(EX.Fido) in iris
    # subClassOf edges: Mammal->Animal, Dog->Mammal
    subclass_edges = [e for e in loader.edges if e.edge_type == str(RDFS.subClassOf)]
    assert len(subclass_edges) == 2
