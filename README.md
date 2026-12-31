# Bifrost Language Models

**App name:** Bifrost Language Models (display form *Bifröst mállíkön*)  
**Publisher:** Origo — **Version:** 28.0.0.0 (AL-Go stamps build and revision) — **Target:** Cloud (BC 28, runtime 17.0)  
**App ID:** `f1722684-0c24-4022-a2e0-0f63154aca76` — **Test app ID:** `9c452c6e-df9b-4eb0-9a54-7ea8f32483ec`  
**Object ID range:** 10035335–10035484 (tests 96000–96199) — **Namespace:** `Origo.Bifrost.LanguageModels`  
**Depends on:** Bifrost Foundation 28.0.26.0 or later  
**Environments:** Business Central online (SaaS) and owned, disposable COSMO Alpaca W1 verification environments

---

## Overview

Bifrost Language Models connects Bifröst to language models. Bifrost Foundation owns the chat itself: the
Bifrost Chat control add-in, the FactBox and Focus pages, `Bifrost Chat Mgt ori`, the chat permission gate and
the MCP Tool Server that lets the assistant read and act on Business Central data under the signed-in user's
own permissions. This app supplies what Foundation leaves open:

- **Language models**: one `Bifrost Language Model ori` row per model, with its chat provider, endpoint, limits
  (including its context size) and skill text.
- **Seven chat providers**: Copilot, OpenAI, Azure OpenAI, Custom LLM, Anthropic, xAI and Google (Gemini),
  behind one provider interface.
- **The chat provider of Bifröst**: `LangModel Chat Provider ori` implements Foundation's `Chat Provider ori`
  and is registered on Foundation's `Chat Provider Type ori` enum. Install and upgrade claim it through
  Foundation's `Setup ori.TryClaimChatProvider` while no other app holds it.
- **The chat on 36 standard pages**: page extensions put Foundation's Bifrost Chat FactBox on the customer,
  vendor, item, sales, purchase, ledger entry and incoming document pages.
- **`LLM.Prompt.Complete`**: a one-shot completion message type for playbooks and scheduled tasks.

The app never stores an API key itself. Every key lives in Foundation's secret store under this app's id,
addressed by a secret code per language model, and is passed as `SecretText` all the way into the HTTP header.

---

## Functional Flow

1. **Create a language model.** An administrator opens **Bifröst mállíkön Setup** (`LangModel Setup ori`)
   from the *Apps* group on the Bifröst Setup page, goes to the language model list and creates a
   `Bifrost Language Model ori` row: a code, a description, the chat provider, the endpoint (`Base URL`,
   `Model`, `Chat Path`, `Models Path`), the limits (`Timeout Seconds`, `Max Tokens`, `Context Tokens`) and
   the skill text that becomes part of the system instruction.
   Selecting **OpenAI** fills an empty or whitespace-only **Base URL** with `https://api.openai.com/`.
   **Chat Path** and **Models Path** remain unchanged; the provider adds its endpoint paths.
   Existing base URLs, including custom Azure OpenAI and proxy endpoints, are preserved.
   Requests trim surrounding whitespace and trailing slashes from the resolved base before adding endpoint paths.

   **Íslenska:** Þegar **OpenAI** er valið fær auður reitur **Grunnslóð** eða reitur með bilum eingöngu gildið
   `https://api.openai.com/`. **Spjallslóð** og **Líkanaslóð** haldast óbreyttar;
   veitandinn bætir við endapunktsslóðum. Fyrirliggjandi grunnslóðir haldast,
   þar á meðal sérsniðnar slóðir fyrir Azure OpenAI og milliliða.
   Beiðnir fjarlægja bil í kringum grunnslóðina og skástrik í lok hennar áður en endapunktsslóð er bætt við.
2. **Store the API key.** On `Bifrost LangModel Card ori` the actions **Set Shared API Key** and
   **Set Personal API Key** write the key through `LangModel Secrets ori` into Foundation's secret store. The
   card only shows the read-only *Shared Key Stored* / *Personal Key Stored* flags. The shared-key actions
   are gated by `BIFROST ChatSvc ori`.
3. **Assign the model to a user.** `User Setup Editor LangMdl ori` adds **Language Model Code** to the
   General group of the Bifröst user setup. Bifrost Chat is shown only to users with a code.
4. **Chat from a record page.** Foundation's FactBox passes the current record to the control add-in and
   calls this app's chat provider, which runs the provider's tool loop against Foundation's MCP Tool Server.
5. **Call it without a UI.** `LLM.Prompt.Complete` sends a prompt (and an optional system prompt) to the
   configured provider and returns the text, with no tools and no conversation state.

### One chat turn

- **History budget.** Each request carries as much earlier conversation as the model's context allows:
  (`Context Tokens` − `Max Tokens` − the tool definitions) × 3.5 characters, less a 10 % margin.
  `Context Tokens` 0 uses the provider default: 32,000 for Custom LLM, 128,000 for OpenAI, Azure OpenAI, xAI
  and Gemini, 200,000 for Anthropic. Foundation's `TrimMessageHistory` keeps the current question; this app then
  removes tool messages whose partner was trimmed away (`LangModel Turn Guard ori`).
- **Figures need a tool.** When a final reply states figures (four or more digits, or a number with a
  separator) and no tool was called in the turn, the model is asked once to verify them with a tool or say it
  cannot. At most one follow-up per turn.
- **The user's own prompt once.** Foundation's `Bootstrap` carries the user's prompt under
  `USER INSTRUCTIONS:`; the providers do not add it again.
- **Copilot** keeps the whole turn in its history (`SetHistoryLength(100)`), so a turn with several tool
  calls does not lose the question.

---

## Benefits

- Each user selects a language model while Foundation applies the user's Business Central permissions to chat tools.
- Personal API keys take precedence over shared keys; administrators can delegate shared-key management separately from chat access.
- One-shot `LLM.Prompt.Complete` returns coded errors for missing parameters, unavailable models and failed providers.

## Logic Flow

1. Foundation dispatches chat to `LangModel Chat Provider ori` (10035382), or a one-shot request to `LLM Prompt Compl Impl ori` (10035396).
2. The app resolves the model and calls its `Bifrost LangModel Provider ori` implementation using the temporary `Bifrost Chat Argument ori` (10035337).
3. The provider resolves credentials, sends the request and returns the response. Tool-enabled chat delegates Business Central tool calls to Foundation; one-shot completion does not call tools.
4. `LangModel Secrets ori` (10035422) marks API-key usage after the provider call, keeping key retrieval read-only.

## Setup & Configuration

| Step | Where | What |
| --- | --- | --- |
| 1 | Extension Management | Enable **Allow HttpClient Requests** for Bifrost Language Models. Every external provider needs it; the **Bifrost Setup** page shows a notification with **Start setup wizard** when it is off for any installed Bifröst app. |
| 2 | **Bifröst Setup** → *Apps* → **Bifröst mállíkön** | Open `LangModel Setup ori` (page 10035421), the single place this module is configured. It reports the number of language models, the default one, the MCP tool count and how many models still need an API key. |
| 3 | `Bifrost LangModel List ori` / `Bifrost LangModel Card ori` | Create one row per language model and fill in the provider and endpoint fields. |
| 4 | `Bifrost LangModel Card ori` actions | **Set / Clear Shared API Key** (needs `BIFROST ChatSvc ori`) and **Set / Clear Personal API Key**. Both use Foundation's masked dialog. **Test Connection** contacts the provider and says whether it answered; for Azure OpenAI it sends one short message to the address a chat uses and says what to check when that fails. |
| 5 | Bifröst User Setup | Assign a language model to each user in **Language Model Code**. |

`Bifrost Language Model ori` (table 10035335) fields:

| Field | Purpose |
| --- | --- |
| `Code` | The model code. It is also the `roleCode` of `LLM.Prompt.Complete` and the `<Code>` part of the secret codes. |
| `Description` | Free text shown in lists and lookups. |
| `Skill` | Markdown blob added to the system instruction for this model. |
| `Default` | Used by `LLM.Prompt.Complete` when neither a role code nor a user language model is given. Not used by Bifrost Chat. |
| `Chat Provider` | Selects the `Bifrost LangModel Provider ori` implementation. |
| `Base URL`, `Chat Path`, `Models Path` | Endpoint of the external provider. Generic `Data.Records.Set` cannot write them (the API key is sent there); only the card and the setup page can. |
| `Chat Path` | Optional, open for Azure OpenAI only. Empty calls `<Base URL>/openai/deployments/<Model>/chat/completions` with the built-in `api-version`. A path that ends in `/responses` uses the Responses API. |
| `Models Path` | Optional, open for Azure OpenAI only. Only used for the lookup in `Model`. When it is empty, the lookup says that no list is available and the deployment name is typed in. |
| `Model` | The provider's model identifier; for Azure OpenAI, the name of the deployment. Mandatory for OpenAI, Azure OpenAI and Custom LLM, like `Base URL`. Anthropic, xAI and Google Gemini have defaults. |
| `Timeout Seconds`, `Max Tokens` | Request limits. |
| `Context Tokens` | The model's context size in tokens; sets the history budget of a chat request. 0 uses the provider default. |

Permissions:

| Set | Grants |
| --- | --- |
| `BIFROST LLM ori` | Full access to the module, but not write access to Foundation's `Chat Gate ori`. |
| `BIFROST LLM Rd ori` | Read-only access to language models. |
| `BIFROST LLM Chat ori` | Execute on every provider codeunit other than Copilot, and the language model secrets. Assign it with Foundation's `BIFROST Chat ori` (the chat gate). |
| `BIFROST ChatSvc ori` | View, set and clear the shared (service) API key. Assigned separately, so "manage the company key" can be delegated without granting chat. |

API keys do not migrate between extensions. An administrator enters the shared key once per model, and each
user enters their personal key once.

---

## Example Scenario

1. An administrator creates an OpenAI language model on **Bifrost Language Models**, enters its endpoint and model identifier, and stores a shared key through the card action.
2. A user with the required chat permissions selects that model in **Language Model Code** on Bifröst User Setup.
3. On a supported Business Central page, the user opens Bifrost Chat and asks a question about the current record. Foundation supplies the record context and checks permissions for each requested tool.

## Objects

Objects use the `ori` affix convention; the enumextension is `LangModel Chat Prov Type ori` (10035384). The free ids are listed in `.claude/CLAUDE.md`.

### Tables

| ID | Name | Purpose |
| --- | --- | --- |
| 10035335 | `Bifrost Language Model ori` | One row per language model: provider, endpoint, limits, context size and the skill markdown. |
| 10035337 | `Bifrost Chat Argument ori` | Temporary DTO of the single-procedure provider interface (inputs, outputs, `Procedure Type`). |
| 10035406 | `Chat Svc Gate ori` | Permission gate for the shared (service) API key. Stores no rows. |
| 10035456 | `LLM Budget Setting ori` | The monthly limit of one Budget Reached event line. |

### Table extension

| ID | Name | Extends | Purpose |
| --- | --- | --- | --- |
| 10035401 | `User Setup LangModel ori` | `User Setup ori` (Foundation) | Adds the per-user field **Language Model Code**. |

### Pages

| ID | Name | Purpose |
| --- | --- | --- |
| 10035342 | `Bifrost Chat Model List ori` | Lookup for picking one of the models the provider reports. |
| 10035343 | `Bifrost LangModel Card ori` | Edits one language model, its skill markdown and its API-key actions. |
| 10035344 | `Bifrost LangModel List ori` | List of language models. |
| 10035421 | `LangModel Setup ori` | The module's own setup page, the only place it is configured. |

### Page extensions

| ID | Name | Extends | Purpose |
| --- | --- | --- | --- |
| 10035346 | `Bifrost Chat CustomerCard ori` | `Customer Card` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035347 | `Bifrost Chat CustomerList ori` | `Customer List` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035348 | `Bifrost Chat BankAccLedgE ori` | `Bank Account Ledger Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035350 | `Bifrost Chat CustLedgEntr ori` | `Customer Ledger Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035349 | `Bifrost Chat DtldCustLEntr ori` | `Detailed Cust. Ledg. Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035351 | `Bifrost Chat GLEntries ori` | `General Ledger Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035352 | `Bifrost Chat ItemLedgEntr ori` | `Item Ledger Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035354 | `Bifrost Chat VATEntries ori` | `VAT Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035353 | `Bifrost Chat ValueEntries ori` | `Value Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035355 | `Bifrost Chat VendLedgEntr ori` | `Vendor Ledger Entries` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035357 | `Bifrost Chat IncomingDoc ori` | `Incoming Document` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035356 | `Bifrost Chat IncomingDocs ori` | `Incoming Documents` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035358 | `Bifrost Chat ItemCard ori` | `Item Card` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035359 | `Bifrost Chat ItemList ori` | `Item List` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035360 | `Bifrost Chat PurchCrMemo ori` | `Purchase Credit Memo` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035361 | `Bifrost Chat PurchCrMemos ori` | `Purchase Credit Memos` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035362 | `Bifrost Chat PurchInvoice ori` | `Purchase Invoice` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035367 | `Bifrost Chat PurchInvoices ori` | `Purchase Invoices` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035363 | `Bifrost Chat PurchOrder ori` | `Purchase Order` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035364 | `Bifrost Chat PurchOrders ori` | `Purchase Orders` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035365 | `Bifrost Chat PurchQuote ori` | `Purchase Quote` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035366 | `Bifrost Chat PurchQuotes ori` | `Purchase Quotes` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035368 | `Bifrost Chat PurchRetOrder ori` | `Purchase Return Order` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035369 | `Bifrost Chat PurchRetOrds ori` | `Purchase Return Orders` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035370 | `Bifrost Chat SalesCrMemo ori` | `Sales Credit Memo` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035371 | `Bifrost Chat SalesCrMemos ori` | `Sales Credit Memos` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035372 | `Bifrost Chat SalesInvoice ori` | `Sales Invoice` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035377 | `Bifrost Chat SalesInvoices ori` | `Sales Invoice List` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035373 | `Bifrost Chat SalesOrder ori` | `Sales Order` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035374 | `Bifrost Chat SalesOrders ori` | `Sales Order List` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035375 | `Bifrost Chat SalesQuote ori` | `Sales Quote` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035376 | `Bifrost Chat SalesQuotes ori` | `Sales Quotes` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035378 | `Bifrost Chat SalesRetOrder ori` | `Sales Return Order` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035379 | `Bifrost Chat SalesRetOrds ori` | `Sales Return Order List` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035380 | `Bifrost Chat VendorCard ori` | `Vendor Card` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035381 | `Bifrost Chat VendorList ori` | `Vendor List` | Adds the Foundation chat FactBox and supplies the current record context. |
| 10035402 | `User Setup Editor LangMdl ori` | `User Setup Editor ori` (Foundation) | Adds the language model field and the chat FactBox to the Bifröst user setup editor. |
| 10035403 | `Setup LangModel ori` | `Setup ori` (Foundation) | Adds exactly one *Apps* action opening `LangModel Setup ori`, plus its actionref in `Category_Apps`. |

### Enums and interface

| ID | Name | Purpose |
| --- | --- | --- |
| 10035338 | `Bifrost Chat Proc. Type ori` | Names the operation to run on the provider interface, so new operations need no new interface method. |
| 10035339 | `Bifrost LangModel Prov. ori` | Selects the provider implementation of a language model. Extensible. |
| — | `Bifrost LangModel Provider ori` (interface) | Single-procedure contract for every chat provider; `Bifrost Chat Proc. Type ori` on the argument record names the operation. |

### Enum extensions

| ID | Name | Extends | Purpose |
| --- | --- | --- | --- |
| 10035340 | `Copilot Capability ori` | `Copilot Capability` (Microsoft) | Registers the Bifrost Chat capability with the Copilot framework. |
| 10035384 | `LangModel Chat Prov Type ori` | `Chat Provider Type ori` (Foundation) | Adds `LanguageModels`, implemented by `LangModel Chat Provider ori`. |
| 10035456 | `LLM Bifrost Event Type ori` | `Bifrost Event Type ori` (Foundation) | Adds the playbook event **Budget Reached**. |
| 10035399 | `LangModel Message Type ori` | `Message Type ori` (Foundation) | Adds `LLM.Prompt.Complete`. |
| 10035400 | `LangModel Req Log Type ori` | `Request Log Type ori` (Foundation) | Adds the `Copilot` and `LLM` request log types with their maskers. |

### Codeunits

| ID | Name | Purpose |
| --- | --- | --- |
| 10035382 | `LangModel Chat Provider ori` | Foundation's `Chat Provider ori` for this app: resolves the user's language model and builds the argument (including the effective context size). |
| 10035384 | `Bifrost LangModel Test Ctx ori` | SingleInstance side channel that hands the card's record context to a provider's TestConnection. |
| 10035385 | `Copilot LangModel Prov. ori` | Copilot provider: System.AI managed resources, no key and no external endpoint. |
| 10035389 | `Bifrost LangModel None ori` | Default no-op provider. |
| 10035390 | `Copilot Install ori` | Copilot capability per database; per company the secret registration and the chat provider claim. |
| 10035391 | `Copilot Upgrade ori` | Repeats the capability and secret registration and the chat provider claim after an upgrade. |
| 10035392 | `Copilot AOAI Func Impl ori` | Implements `AOAI Function` so MCP tools can be registered with Copilot dynamically. |
| 10035393 | `Copilot Chat Proxy ori` | Copilot tool loop against Azure OpenAI through System.AI. |
| 10035394 | `Copilot Req Log Masker ori` | Masker for Copilot request log entries; logging happens only in debug mode. |
| 10035395 | `Copilot Default Skill ori` | The default skill text of the Copilot language model. |
| 10035396 | `LLM Prompt Compl Impl ori` | `LLM.Prompt.Complete`: one-shot completion, coded errors, contract chapters. |
| 10035408 | `LangModel Field Restrict ori` | Restricts generic data writes to endpoint fields and supplies the dedicated-page hint. Execute is inherent (#222): Foundation raises the guard events for every caller. |
| 10035409 | `LLM Req Log Masker ori` | Strips API keys from logged LLM requests and redacts bodies outside debug mode. |
| 10035410 | `LangModel Prov. Base ori` | Shared helpers: config resolution, service-key permission check, token-usage parsing, multi-modal messages and safe prompt error mapping. |
| 10035411 | `LangModel API Client ori` | HTTP client with a caller-supplied auth header and safe one-shot transport for all six external providers. |
| 10035412 | `LangModel Chat Proxy ori` | The OpenAI-compatible tool loop (Chat Completions and Responses) against Foundation's MCP Tool Server. |
| 10035413 | `OpenAI LangModel Prov. ori` | OpenAI provider (Bearer token). |
| 10035414 | `Azure OAI LangModel Prov. ori` | Azure OpenAI provider (`api-key` header, deployment-specific chat and models paths). |
| 10035415 | `Custom LLM LangModel Prov. ori` | Self-hosted OpenAI-compatible provider (`x-api-key`): Ollama, vLLM and similar. |
| 10035416 | `Anthropic LangModel Prov. ori` | Anthropic (Claude) provider (`x-api-key` plus `anthropic-version`). |
| 10035417 | `Anthropic LangModel Proxy ori` | Anthropic tool loop over the Messages API. |
| 10035418 | `xAI LangModel Prov. ori` | xAI (Grok): chat completions for text, the Responses API for files. |
| 10035419 | `Gemini LangModel Prov. ori` | Google Gemini: OpenAI-compatible chat, native `generateContent` for files, `x-goog-api-key` header. |
| 10035422 | `LangModel Secrets ori` | This app's facade over Foundation's `Secret Store ori`; owns the `LANGMODEL-*` secret codes. |
| 10035423 | `LangModel Registration ori` | One `OnRegisterApps` subscriber that registers this app and its setup page with Foundation's `App Registry ori`. |
| 10035425 | `LangModel Turn Guard ori` | The rules of one chat turn: history budget, orphaned tool messages, the figures follow-up. |
| 10035456 | `LLM Budget Reached Event ori` | The Budget Reached event: values, sample, limit settings and line matching. |
| 10035457 | `LLM Budget Monitor ori` | Reports the event when saved usage passes a stored limit. |

### Permission sets

| ID | Name | Purpose |
| --- | --- | --- |
| 10035398 | `BIFROST LLM Chat ori` | Provider execute, secrets and read on the language model table. Assign with Foundation's `BIFROST Chat ori`. |
| 10035404 | `BIFROST LLM ori` | Full access to the module. |
| 10035405 | `BIFROST LLM Rd ori` | Read-only access to language models. |
| 10035426 | `BIFROST LLM Full ori` (permissionsetextension) | Adds the `BIFROST LLM ori` grants to Foundation's `BIFROST Full ori`. |
| 10035427 | `BIFROST LLM Read ori` (permissionsetextension) | Adds the `BIFROST LLM Rd ori` grants to Foundation's `BIFROST Read ori`. |
| 10035407 | `BIFROST ChatSvc ori` | The shared (service) API key gate. |

---

## Playbook event: Budget Reached

The app reports **Budget Reached** when saved usage passes a monthly limit of a language model, so that a playbook can react, for example by notifying the person responsible. It uses Foundation's event contract only; Orchestrator is not needed.

| Value | Type | Meaning |
| --- | --- | --- |
| `model` | text | Language model code. The main record is the Language Model. |
| `period` | text | Calendar month, `yyyy-MM`. |
| `amountBefore`, `amount` | decimal | Estimated cost of the month before and after the save. |
| `currencyCode` | text | Usage currency of the cost. Currencies are never added together. |
| `tokensBefore`, `tokens` | integer | Input and output tokens of the month, across currencies. |

- **Example filter** (table view of the event line): `WHERE(Code=FILTER(GPT))`.
- **Limit** (setup page `LLM Budget Setup ori`, or `limitType` = `Cost` or `Tokens` and `limit` through the setup interface): a line matches when the total before is below the limit and the total after is at or above it. Each model is counted by itself.
- **Missing values:** a line can be turned on without a limit type or a limit, but it does not run until both are filled in. The Settings text of the line and the setup page say which one is missing. A limit type cannot be emptied, and a limit must be above zero.
- **A notice only:** no call is stopped, delayed or changed. Cost is an estimate from the prices on the Language Model card; without prices a cost limit never fires. **Record LLM Usage** must be on.
- **Transaction:** the event is raised in the same transaction as the usage row. A listener must contain its own failures; an unhandled listener error reaches the caller and rolls the usage row back.
- **One save:** one occurrence per model, month and currency, with the cost before the first and after the last row. When a save has several currencies, the save's token change is on the first currency's occurrence; the others have `tokensBefore` equal to `tokens`, so a token limit is passed once. Another save's rows in between start a new occurrence, so no two occurrences cover the same part of the month.
- **No lock:** the month's total up to a row is every entry up to its entry number, uncommitted ones included, so two saves at once see each other in one order. A save that is later rolled back can have been counted by another.
- A retention policy that deletes usage of the current month lowers the total, so a limit can be passed again.

---

## Dependencies

| App | ID | Purpose |
| --- | --- | --- |
| Bifrost Foundation | `7505e808-6e52-4b96-a328-82573391297a` | 28.0.26.0 or later: the public `MCP Tool Server ori.GetSessionTimeBlock()`, the `Retryable` error code, message-type kernel, the chat (control add-in, FactBox, `Bifrost Chat Mgt ori`, MCP Tool Server, chat gate), the secret store, the request log, `User Setup ori`, `Setup ori` and its public `TryClaimChatProvider`. |

`app.json` declares no other dependency and `internalsVisibleTo` only the test app *Bifrost Language Models -
Tests* (stripped from Default builds by `.AL-Go/PipelineInitialize.ps1`). It suppresses **AA0215** and **AS0081**
only.

---

## Documentation

All public documentation lives in [businesscentralal/bifrost](https://github.com/businesscentralal/bifrost) and is
published at <https://businesscentralal.github.io/bifrost>, in English and Icelandic. There are no `docs/` or
`Help/` folders in this repository (an approved deviation from Origo PR gateway check 8).

| What | Where |
| --- | --- |
| Product documentation | <https://businesscentralal.github.io/bifrost/en-us/language-models/> |
| In-product help (en-US and is-IS) | <https://businesscentralal.github.io/bifrost/en-us/help/language-models/> |
| Release notes | [CHANGELOG.md](CHANGELOG.md) |

The contract of `LLM.Prompt.Complete` is served by the app at runtime through `Help.Implementation.Get`.

### Context-Sensitive Help

`app.json` declares `contextSensitiveHelpUrl` = `https://businesscentralal.github.io/bifrost/{0}/help/language-models/`
and `supportedLocales` `["en-US", "is-IS"]`, so every help page must exist in both locales on the site. Pages carry
the Docusaurus **slug**. `tools/Test-HelpLinks.ps1` (workflow *Help Links*) checks them against the site.

| Slug | Pages that use it |
| --- | --- |
| `bifrost-chat` | The 36 `Bifrost Chat <Page> ori` page extensions |
| `bifrost-lang-model-card` | `Bifrost LangModel Card ori` |
| `bifrost-lang-model-list` | `Bifrost LangModel List ori` |
| `language-models-setup` | `LangModel Setup ori` |

When you add a page, add `help/language-models/<slug>.md` in the site repository together with its Icelandic
translation under `i18n/is-IS/docusaurus-plugin-content-docs-help-language-models/current/`.

---

## Repository layout

| Folder | Content |
| --- | --- |
| `app/` | The AppSource app (`Bifrost Language Models`) |
| `app/src/BifrostChat/` | The chat provider, page extensions and the `LanguageModel/`, `Copilot/` and `Message Types/` folders |
| `app/src/Extensions/` | Extensions of Bifrost Foundation objects (enums, table, pages) |
| `app/src/Providers/Shared/` | `LangModel Prov. Base ori`, `LangModel API Client ori`, `LangModel Chat Proxy ori`, `LangModel Turn Guard ori`, `Chat Svc Gate ori`, `LLM Req Log Masker ori` |
| `app/src/Providers/OpenAI/`, `AzureOpenAI/`, `CustomLLM/`, `Anthropic/`, `xAI/`, `Gemini/` | The six external chat providers |
| `app/src/Setup/` | `LangModel Setup ori`, `LangModel Secrets ori`, `LangModel Registration ori` |
| `app/src/Permission Set/` | `BIFROST LLM ori`, `BIFROST LLM Rd ori`, `BIFROST LLM Chat ori`, `BIFROST ChatSvc ori` and the Full/Read role extensions |
| `app/Translations/` | Icelandic translation (`Bifrost Language Models.is-IS.xlf`, built by `tools/Update-IcelandicXlf.ps1`) |
| `test/` | Test app (`Bifrost Language Models - Tests`, object range 96000–96199) |
| `test/reports/` | Internal test reports, not published |
| `tools/` | Source guards and the Icelandic xlf builder (the same scripts Bifrost Foundation uses), and `Set-TestLanguageModels.ps1`, which sets up one language model per provider with its key from a local secret store and runs a chat turn against each |
| `.AL-Go/`, `.github/` | AL-Go for GitHub / COSMO Alpaca pipeline configuration and the *Source Guards* and *Help Links* workflows |

---

## Development

- Open `al.code-workspace` in VS Code.
- Create an owned, disposable GitHub-origin COSMO Alpaca W1 environment for the branch. Publish and run tests there; record the tested SHA and app versions, then delete the environment and verify deletion.
- Compile locally with `alc.exe` plus CodeCop, UICop and AppSourceCop. Zero errors and zero warnings beyond the
  suppressions in `app.json` is the bar. Symbols live in `app/.alpackages` (Microsoft symbols plus the current
  Bifrost Foundation `.app`); test symbols in `test/.alpackages`.

  ```
  alc.exe /project:app /packagecachepath:app/.alpackages /out:app/output/languagemodels.app ^
          /analyzer:<CodeCop.dll> /analyzer:<UICop.dll> /analyzer:<AppSourceCop.dll>
  ```

- After changing captions: compile, run `tools/Update-IcelandicXlf.ps1`, compile again. Before a PR run the
  guards in `tools/` (CI runs all but the xlf check): `Test-IcelandicXlfInSync`, `Test-MixedLanguageLabels`,
  `Test-PermissionCoverage`, `Test-ContractParameterKeys`, `Test-NoObsolete`, `Test-NoClientCallstack`,
  `Test-ValidatedTableView`, `Test-IcelandicKeywordCounts`, and `Test-HelpLinks -DocsPath <bifrost checkout>`.
- Publish and run the tests without VS Code (pwsh 7, credential from the user-level env vars `BC28IS_USER` /
  `BC28IS_PASSWORD`, never from files): `bc-origo-bifrost-core/tools/Publish-BifrostApp.ps1 -AppFile <.app>`
  and `bc-origo-bifrost-core/tools/Run-BifrostTests.ps1 -TestAppJson test/app.json`.
- Command-line `alc` runs AppSourceCop when its analyzer is loaded. `app/AppSourceCop.json` supplies the mandatory `ori` affix. An eligible unnamespaced missing-affix control must report AS0011; a multi-level namespace alone is not an eligible negative control.
- Standards: [Origo BC Development Standards](https://github.com/OrigoSoftwareSolutions/bc-dev-standards).
  Project rules are in `.claude/CLAUDE.md`.

---

© 2026 Origo ehf.

<!-- AUTO-UPDATE-START -->
# COSMO Alpaca AL-Go AppSource App Template

[![Use this template](https://github.com/microsoft/AL-Go/assets/10775043/ca1ecc85-2fd3-4ab5-a866-bd2e7e80259d)](https://github.com/new?template_name=Alpaca-AppSource-Template&template_owner=cosmoconsult)

This template repository can be used for managing AppSource Apps for Business Central.

It is a customized version of the [AL-Go-AppSource](https://github.com/microsoft/AL-Go-AppSource) template and is designed to be used with [COSMO Alpaca](https://cosmoconsult.com/cosmo-alpaca).

> [!NOTE]
> If you created this repository using the GitHub web UI (for example by clicking **Use this template** on GitHub.com) instead of creating it from the COSMO Alpaca VS Code extension, you must initialize it using the [COSMO Alpaca VS Code extension](https://marketplace.visualstudio.com/items?itemName=cosmoconsult.cosmo-alpaca).  To do this, simply right-click on the repository in VS Code and select _Initialize_.

Please go to https://aka.ms/AL-Go and [COSMO Docs](https://docs.cosmoconsult.com/en-us/cloud-service/alpaca) to learn more.
<!-- AUTO-UPDATE-END -->
