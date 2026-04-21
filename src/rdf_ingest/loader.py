"""Loader implementations: write Nodes/Edges to a target sink.

- InMemoryLoader: collects records in lists; used in tests and --dry-run.
- SnowparkLoader: writes to Snowflake KG_NODE / KG_EDGE tables via Snowpark.
  Lazily imports snowflake-snowpark-python so the core package remains
  installable without the Snowflake dependency.
"""
from __future__ import annotations

import json
from abc import ABC, abstractmethod
from typing import Any, Iterable

from rdf_ingest.models import Edge, Node


class Loader(ABC):
    """Abstract destination for mapped records."""

    @abstractmethod
    def load(self, records: Iterable[Node | Edge]) -> dict[str, int]:
        """Persist records. Returns a stats dict like {'nodes': N, 'edges': M}."""


class InMemoryLoader(Loader):
    """Collects records in memory for inspection and tests."""

    def __init__(self) -> None:
        self.nodes: list[Node] = []
        self.edges: list[Edge] = []

    def load(self, records: Iterable[Node | Edge]) -> dict[str, int]:
        for r in records:
            if isinstance(r, Node):
                self.nodes.append(r)
            elif isinstance(r, Edge):
                self.edges.append(r)
        return {"nodes": len(self.nodes), "edges": len(self.edges)}


class SnowparkLoader(Loader):
    """Writes records to Snowflake via Snowpark.

    Requires `pip install rdf-ingest[snowflake]`. The Snowpark Session is
    injected; this loader does not create its own connection.

    Tables expected: KG_NODE (NODE_ID, IRI, NODE_TYPE, LABEL, PROPERTIES),
                     KG_EDGE (EDGE_ID, SOURCE_NODE_ID, TARGET_NODE_ID, EDGE_TYPE, PROPERTIES).
    Schemas must match sql/02_create_tables.sql.
    """

    def __init__(self, session: Any, database: str, schema: str, chunk_size: int = 10_000,
                 mode: str = "append") -> None:
        self.session = session
        self.database = database
        self.schema = schema
        self.chunk_size = chunk_size
        if mode not in ("append", "overwrite"):
            raise ValueError("mode must be 'append' or 'overwrite'")
        self.mode = mode

    # --- serialization helpers ------------------------------------------------

    @staticmethod
    def _node_row(n: Node) -> dict[str, Any]:
        return {
            "NODE_ID": n.node_id,
            "IRI": n.iri,
            "NODE_TYPE": list(n.node_type),
            "LABEL": n.label,
            "PROPERTIES": json.dumps(n.properties),
        }

    @staticmethod
    def _edge_row(e: Edge) -> dict[str, Any]:
        return {
            "EDGE_ID": e.edge_id,
            "SOURCE_NODE_ID": e.source_node_id,
            "TARGET_NODE_ID": e.target_node_id,
            "EDGE_TYPE": e.edge_type,
            "PROPERTIES": json.dumps(e.properties),
        }

    # --- main entry -----------------------------------------------------------

    def load(self, records: Iterable[Node | Edge]) -> dict[str, int]:
        try:
            import pandas as pd  # noqa: F401  (imported for write_pandas)
        except ImportError as e:
            raise ImportError(
                "SnowparkLoader requires pandas. Install with: pip install rdf-ingest[snowflake]"
            ) from e

        node_rows: list[dict[str, Any]] = []
        edge_rows: list[dict[str, Any]] = []
        counts = {"nodes": 0, "edges": 0}

        def flush_nodes() -> None:
            if not node_rows:
                return
            self._write(node_rows, "KG_NODE", first_flush_nodes[0])
            counts["nodes"] += len(node_rows)
            node_rows.clear()
            first_flush_nodes[0] = False

        def flush_edges() -> None:
            if not edge_rows:
                return
            self._write(edge_rows, "KG_EDGE", first_flush_edges[0])
            counts["edges"] += len(edge_rows)
            edge_rows.clear()
            first_flush_edges[0] = False

        # Track whether we've already written the first chunk. In 'overwrite'
        # mode, only the first write truncates; subsequent chunks append.
        first_flush_nodes = [self.mode == "overwrite"]
        first_flush_edges = [self.mode == "overwrite"]

        for r in records:
            if isinstance(r, Node):
                node_rows.append(self._node_row(r))
                if len(node_rows) >= self.chunk_size:
                    flush_nodes()
            elif isinstance(r, Edge):
                edge_rows.append(self._edge_row(r))
                if len(edge_rows) >= self.chunk_size:
                    flush_edges()

        flush_nodes()
        flush_edges()
        return counts

    def _write(self, rows: list[dict[str, Any]], table: str, truncate_first: bool) -> None:
        import pandas as pd

        df = pd.DataFrame(rows)
        fully_qualified = f"{self.database}.{self.schema}.{table}"
        mode = "overwrite" if truncate_first else "append"
        # Snowpark's write_pandas handles chunking, compression, and type inference.
        self.session.write_pandas(
            df,
            table_name=table,
            database=self.database,
            schema=self.schema,
            auto_create_table=False,
            overwrite=(mode == "overwrite"),
        )
