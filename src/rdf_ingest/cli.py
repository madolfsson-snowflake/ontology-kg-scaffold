"""Command-line interface for local testing and dry runs.

Usage:
    python -m rdf_ingest <file.ttl> --config config.yaml [--dry-run] [--stats]
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from rdf_ingest.config import Config, load_config
from rdf_ingest.loader import InMemoryLoader
from rdf_ingest.mapper import map_triples
from rdf_ingest.models import Edge, Node
from rdf_ingest.parser import parse_source


def _build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="rdf-ingest",
        description="Parse an RDF/OWL file into Nodes and Edges.",
    )
    p.add_argument("source", help="Path to the RDF file (ttl, rdf, owl, nt, n3, jsonld)")
    p.add_argument("--config", help="Path to YAML config (optional)", default=None)
    p.add_argument("--format", help="Explicit rdflib format override", default=None)
    p.add_argument("--dry-run", action="store_true",
                   help="Parse and map but do not write anywhere (default).")
    p.add_argument("--stats", action="store_true",
                   help="Print summary counts of nodes, edges, and types.")
    p.add_argument("--show", type=int, default=0,
                   help="Print the first N Node and Edge records as JSON.")
    return p


def _record_to_dict(r: Node | Edge) -> dict:
    if isinstance(r, Node):
        return {
            "kind": "node",
            "node_id": r.node_id,
            "iri": r.iri,
            "node_type": list(r.node_type),
            "label": r.label,
            "properties": r.properties,
        }
    return {
        "kind": "edge",
        "edge_id": r.edge_id,
        "source_node_id": r.source_node_id,
        "target_node_id": r.target_node_id,
        "edge_type": r.edge_type,
    }


def main(argv: list[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)

    config = load_config(args.config) if args.config else Config()
    source_path = Path(args.source)
    source_hint = source_path.resolve().as_uri()

    triples = parse_source(source_path, format=args.format)
    loader = InMemoryLoader()
    loader.load(map_triples(triples, config, source_hint=source_hint))

    if args.show > 0:
        for n in loader.nodes[: args.show]:
            print(json.dumps(_record_to_dict(n), default=str))
        for e in loader.edges[: args.show]:
            print(json.dumps(_record_to_dict(e), default=str))

    if args.stats or args.dry_run or not args.show:
        type_counts: dict[str, int] = {}
        for n in loader.nodes:
            for t in n.node_type or ("<untyped>",):
                type_counts[t] = type_counts.get(t, 0) + 1
        edge_type_counts: dict[str, int] = {}
        for e in loader.edges:
            edge_type_counts[e.edge_type] = edge_type_counts.get(e.edge_type, 0) + 1

        print(
            json.dumps(
                {
                    "nodes": len(loader.nodes),
                    "edges": len(loader.edges),
                    "node_types": dict(sorted(type_counts.items(), key=lambda kv: -kv[1])[:20]),
                    "edge_types": dict(sorted(edge_type_counts.items(), key=lambda kv: -kv[1])[:20]),
                },
                indent=2,
            )
        )

    return 0


if __name__ == "__main__":
    sys.exit(main())
