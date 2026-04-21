#!/usr/bin/env bash
# =============================================================================
# deploy.sh
# -----------------------------------------------------------------------------
# One-shot deployment: zips the rdf_ingest package, uploads to the Snowflake
# stage, and runs scripts 01-03 in order.
#
# Prerequisites:
#   - snowsql installed and a connection configured (~/.snowsql/config)
#   - You have run `pip install -e .` locally (not strictly required, but the
#     package must be importable to validate before upload)
#
# Usage:
#   ./scripts/deploy.sh --connection <conn_name>
#
# Environment overrides:
#   DATABASE=KG_SCAFFOLD SCHEMA=ONTOLOGY STAGE=ONTOLOGY_STAGE ./scripts/deploy.sh -c mydev
# =============================================================================
set -euo pipefail

CONNECTION=""
DATABASE="${DATABASE:-KG_SCAFFOLD}"
SCHEMA="${SCHEMA:-ONTOLOGY}"
STAGE="${STAGE:-ONTOLOGY_STAGE}"

while [[ $# -gt 0 ]]; do
    case $1 in
        -c|--connection) CONNECTION="$2"; shift 2 ;;
        -h|--help)
            grep -E '^# ' "$0" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) echo "Unknown arg: $1"; exit 1 ;;
    esac
done

if [[ -z "$CONNECTION" ]]; then
    echo "ERROR: --connection <name> is required" >&2
    exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

echo ">>> [1/5] Running environment setup"
snowsql -c "$CONNECTION" -f sql/01_setup_environment.sql

echo ">>> [2/5] Creating KG_NODE and KG_EDGE"
snowsql -c "$CONNECTION" -d "$DATABASE" -s "$SCHEMA" -f sql/02_create_tables.sql

echo ">>> [3/5] Packaging rdf_ingest"
rm -f rdf_ingest.zip
(cd src && zip -qr ../rdf_ingest.zip rdf_ingest)
echo "    created rdf_ingest.zip ($(du -h rdf_ingest.zip | cut -f1))"

echo ">>> [4/5] Uploading package to @$STAGE/packages/"
snowsql -c "$CONNECTION" -d "$DATABASE" -s "$SCHEMA" \
    -q "PUT file://$REPO_ROOT/rdf_ingest.zip @$STAGE/packages/ AUTO_COMPRESS=FALSE OVERWRITE=TRUE;"

echo ">>> [5/5] Installing SP_INGEST_ONTOLOGY"
snowsql -c "$CONNECTION" -d "$DATABASE" -s "$SCHEMA" -f sql/03_install_ingest_procedure.sql

echo ""
echo "Done. Next:"
echo "  1. PUT your ontology file to @$STAGE/ontologies/"
echo "  2. PUT your YAML config to @$STAGE/configs/ (optional)"
echo "  3. CALL SP_INGEST_ONTOLOGY('@$STAGE/ontologies/<file>', '<format>', '<config or empty>', '<overwrite|append>');"
echo "  4. Run sql/99_smoke_test.sql to verify"
