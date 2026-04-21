# Contributing

## Development setup

```bash
# Clone and enter the repo
git clone <repo-url>
cd <repo>

# Create venv and install with dev extras
python -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
```

## Running tests

```bash
pytest tests/ -v
```

Tests do not require network access or a Snowflake connection. The `SnowparkLoader` is excluded from unit tests; it's exercised end-to-end by running the scaffold against a real Snowflake account.

## Code style

- Follow the conventions in `pyproject.toml` (ruff with 100-char line length, Python 3.11 target).
- Run `ruff check .` and `ruff format .` before committing.
- Type-hint public function signatures.
- Docstrings on every public module, class, and function.

## SQL style

- UPPERCASE keywords, snake_case identifiers.
- Header comment block on every script: purpose, prerequisites, placeholders.
- Scripts must be idempotent (`CREATE OR REPLACE` / `IF NOT EXISTS`).
- No domain-specific references. If you need an example, use abstract placeholders (`<REPLACE_...>`).

## Pull requests

- One concern per PR. Split ingestion changes from SQL changes from doc changes.
- Include a test for any new mapper behaviour.
- Update `CHANGELOG.md` under `## [Unreleased]`.

## What not to commit

- `.env`, credentials, key files, Snowflake connection details.
- Ontology source files (`.owl`, `.rdf`, `.ttl`) outside `tests/fixtures/`.
- Generated zip packages (`rdf_ingest.zip`).
- Any domain data, real or synthetic.

All of the above are covered by `.gitignore`; double-check `git status` before every commit.
