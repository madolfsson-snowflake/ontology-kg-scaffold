"""rdf_ingest — generic RDF/OWL ingestion scaffold for Snowflake knowledge graphs.

Decompose RDF triples into normalized Node and Edge records that fit a simple
relational schema (KG_NODE, KG_EDGE), suitable for graph traversal via
precomputed closure tables.

See `mapper.py` for the full decomposition decision table.
"""
from rdf_ingest.config import Config, load_config
from rdf_ingest.loader import InMemoryLoader, Loader
from rdf_ingest.mapper import map_triples
from rdf_ingest.models import Edge, Node
from rdf_ingest.parser import parse_source

__all__ = [
    "Config",
    "Edge",
    "InMemoryLoader",
    "Loader",
    "Node",
    "load_config",
    "map_triples",
    "parse_source",
]

__version__ = "0.1.0"
