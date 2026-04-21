-- =============================================================================
-- cortex_agent_template.sql
-- -----------------------------------------------------------------------------
-- Cortex Agent that orchestrates between Cortex Analyst (structured queries
-- via the semantic view) and Cortex Search (fuzzy entity lookup).
--
-- The agent chooses which tool to call based on the user's question. Give it
-- clear tool descriptions and sample questions so routing is reliable.
--
-- Snowflake Cortex Agent syntax is evolving. This template targets the
-- CREATE AGENT DDL available in recent preview. If your account is on an
-- older API, use the REST endpoint or the CLI (`cortex agents create`).
--
-- Placeholders:
--   <REPLACE_AGENT_NAME>          -- e.g. ONTOLOGY_AGENT
--   <REPLACE_SEMANTIC_VIEW>       -- fully-qualified semantic view reference
--   <REPLACE_SEARCH_SERVICE>      -- fully-qualified search service reference
--   <REPLACE_DOMAIN_DESCRIPTION>  -- one paragraph about your domain
-- =============================================================================

CREATE OR REPLACE AGENT <REPLACE_AGENT_NAME>
    COMMENT = 'Natural-language interface to the ontology knowledge graph.'
AS $$
{
  "instructions": {
    "response":
      "You are an expert on <REPLACE_DOMAIN_DESCRIPTION>. Use the tools below to answer questions. Prefer the semantic_query tool for aggregations, filters, and structured lookups. Use entity_search when the user mentions a term you cannot identify precisely. Cite the concrete ontology labels you use in your answer.",
    "orchestration":
      "If the question references a specific ontology term, resolve it first with entity_search, then pass the resolved NODE_ID to semantic_query. For aggregate or hierarchical questions, go straight to semantic_query (the semantic view already knows about closure tables). Ask a clarifying question if the user's intent is ambiguous."
  },
  "tools": [
    {
      "tool_spec": {
        "type": "cortex_analyst_text_to_sql",
        "name": "semantic_query",
        "description": "Generate SQL over the ontology and linked data products. Use for aggregations, filters by hierarchy (via closure tables), and any question involving linked data product tables."
      }
    },
    {
      "tool_spec": {
        "type": "cortex_search",
        "name": "entity_search",
        "description": "Find the NODE_ID for an ontology entity given a natural-language term. Returns top matches with LABEL, IRI, NODE_TYPE."
      }
    }
  ],
  "tool_resources": {
    "semantic_query": {
      "semantic_view": "<REPLACE_SEMANTIC_VIEW>"
    },
    "entity_search": {
      "name": "<REPLACE_SEARCH_SERVICE>",
      "max_results": 5,
      "title_column": "LABEL",
      "id_column": "NODE_ID"
    }
  },
  "sample_questions": [
    {"question": "How many entities exist per node type?"},
    {"question": "List all descendants of <SOME_LABEL>."},
    {"question": "Which data product rows are linked to <SOME_LABEL> or any of its descendants?"},
    {"question": "Find entities similar to the phrase '<FREE_TEXT>'."}
  ]
}
$$;

SHOW AGENTS LIKE '<REPLACE_AGENT_NAME>';

-- USAGE -------------------------------------------------------------------
-- Invoke from Snowsight (Cortex Agent UI), the REST API, or:
--
--   cortex agents describe <REPLACE_AGENT_NAME>
--
-- To iterate on instructions without recreating the whole agent, use
-- ALTER AGENT or the CLI `cortex agents update`.
-- -------------------------------------------------------------------------
