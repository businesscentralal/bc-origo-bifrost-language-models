# Bifrost Language Models: big picture for story writers

> Draft 05.12.2026. Read with the portfolio page kept in the private support repository. Lines marked
> `UNVERIFIED (from architect memory, <date>)` were not found in this repo's `.claude/CLAUDE.md`, `AGENTS.md` or
> `README.md` on 05.12.2026.

## Purpose
Chat with Business Central beside the open record, through Copilot, OpenAI, Azure OpenAI, Anthropic, Google Gemini,
xAI or a custom model; chat providers, the MCP tool server and LLM prompt message types (README, public docs data).

## In scope
- Chat providers and their setup, the in-BC chat, the tool server, `LLM.*` message types.

## Out of scope
- Playbook execution and scheduling (Bifrost Orchestrator); LLM steps run inside playbooks there.
- MCP server/gateway defects: reported to the MCP server's repository, never worked around here.
  UNVERIFIED (from architect memory, 06.11 and 18.11.2026).

## Neighbours and ownership
- Depends on Foundation 28.0.17 (app.json). Orchestrator calls `LLM.*` types as playbook steps.
- Secrets (API keys) live in Foundation's secret store (CLAUDE.md "Setup Page and Secrets").

## Standing design rules
| Rule | Date | Source |
|---|---|---|
| `LLM.Prompt.Complete` is left out of the public MCP roster by design; its value is as an Orchestrator playbook step; never file "missing from roster" | 14.10.2026 | UNVERIFIED (memory foundation-design-rules, language-models#63) |
| No per-app HTTP workaround (`Allow HttpClient Requests` writes) | 15.10.2026 | UNVERIFIED (memory) |
| Three-part names; new types need Gunnar's decision | 16.10 / 06.11.2026 | UNVERIFIED in this repo |
| Icelandic XLF generated from `is-IS=` comments; fix the comment, regenerate | 14.10.2026 | UNVERIFIED (memory appsource-readiness-includes-translations) |
| Product docs never put the in-BC chat in the headline | 14.10.2026 | UNVERIFIED (memory bifrost-documentation-rules) |

## Current direction and sequencing
- Released on AppSource (28.0.6 public). A new release raises the Foundation floor only when it needs a newer public object.

## A story here must always state
1. Provider(s) affected and the API shape (e.g. chat completions vs responses) with a test that runs without a live key.
2. Affected message types with effect; whether any is new (Gunnar decision link).
3. Secret codes touched; no key ever in a table, log or error.
4. Permission sets touched.
5. Whether Orchestrator playbooks that call the type are affected.
