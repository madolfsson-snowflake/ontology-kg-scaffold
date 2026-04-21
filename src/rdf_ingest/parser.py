"""RDF source parser: thin wrapper over rdflib.Graph with format auto-detection."""
from __future__ import annotations

from pathlib import Path
from typing import Iterator

from rdflib import BNode, Graph, Literal, URIRef

# rdflib's parser name mapping, normalized for common file extensions.
_FORMAT_BY_EXT = {
    ".ttl": "turtle",
    ".n3": "n3",
    ".nt": "nt",
    ".xml": "xml",
    ".rdf": "xml",
    ".owl": "xml",
    ".jsonld": "json-ld",
}

Triple = tuple[URIRef | BNode, URIRef, URIRef | BNode | Literal]


def detect_format(path: str | Path, explicit: str | None = None) -> str:
    """Return the rdflib format string for a file path.

    Args:
        path: Path to the RDF file.
        explicit: If provided, overrides auto-detection.

    Raises:
        ValueError: If the format cannot be inferred.
    """
    if explicit:
        return explicit
    ext = Path(path).suffix.lower()
    if ext not in _FORMAT_BY_EXT:
        raise ValueError(
            f"Unknown RDF format for extension {ext!r}. "
            f"Supported: {sorted(_FORMAT_BY_EXT)}. Pass format= explicitly."
        )
    return _FORMAT_BY_EXT[ext]


def parse_source(path: str | Path, format: str | None = None) -> Iterator[Triple]:
    """Parse an RDF source and yield (subject, predicate, object) triples.

    rdflib does not stream natively from all formats; this implementation
    loads the file into a Graph and iterates. For very large ontologies,
    consider splitting the source upstream.

    Args:
        path: Path to an RDF file (ttl, n3, nt, xml/rdf/owl, jsonld).
        format: Optional explicit rdflib format. Auto-detected from extension otherwise.

    Yields:
        (s, p, o) triples using rdflib term types (URIRef/BNode/Literal).
    """
    fmt = detect_format(path, format)
    g = Graph()
    g.parse(str(path), format=fmt)
    yield from iter(g)
