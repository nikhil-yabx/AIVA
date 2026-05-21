# Migration Impact: Anthropic → Groq

**Date:** 2026-05-21  
**Reason:** Confidentiality — move AI workloads off Anthropic platform  
**Scope:** AI chat + extraction pipeline only. Auth, LMS, frontend unaffected.

---

## TL;DR

Not a base-URL swap. Three layers must change together:

1. **Gem + client** — `anthropic` gem removed; OpenAI-compatible client added pointed at `api.groq.com`
2. **API shape** — Anthropic and Groq return different response structures; `extract_text` must be rewritten in both services
3. **System prompt placement** — Anthropic accepts `system:` as a top-level param; Groq does not; it must move into the `messages` array

If only one layer changes without the others, either boot fails (`NameError`) or specs pass while production silently returns garbage.

---

## Affected Files (13 files + 4 cassettes)

### Runtime

| File | Change | Complexity |
|------|--------|------------|
| `Gemfile` | Remove `gem "anthropic", "~> 0.3"`. Add `gem "ruby-openai"` (OpenAI-compatible, works with Groq). Run `bundle install`. | trivial |
| `config/initializers/anthropic.rb` | **Rename → `groq.rb`**. Replace `ANTHROPIC_CLIENT = Anthropic::Client.new(access_token: ...)` with `GROQ_CLIENT = OpenAI::Client.new(access_token: ENV.fetch("GROQ_API_KEY") { ... }, uri_base: "https://api.groq.com/openai/v1/")`. Update env var name and production guard message. | trivial |
| `app/services/claude_chat_service.rb` | **Rename → `groq_chat_service.rb`**, class → `GroqChatService`. Three sub-changes — see §API Shape below. | standard |
| `app/services/claude_extraction_service.rb` | **Rename → `groq_extraction_service.rb`**, class → `GroqExtractionService`. Same three sub-changes. | standard |
| `app/controllers/api/v1/messages_controller.rb` | Lines 27 and 64: `ClaudeChatService` → `GroqChatService`. No other change. | trivial |
| `app/controllers/api/v1/uploads_controller.rb` | Line 37: `ClaudeExtractionService` → `GroqExtractionService`. No other change. | trivial |

### Config / Env

| File | Change | Complexity |
|------|--------|------------|
| `.env.example` | Replace `ANTHROPIC_API_KEY`, `CLAUDE_CHAT_MODEL`, `CLAUDE_EXTRACTION_MODEL` with `GROQ_API_KEY`, `GROQ_CHAT_MODEL`, `GROQ_EXTRACTION_MODEL`. Update example model values. | trivial |
| `README.md` | Env-var table rows 42–44: same renames. Opening paragraph: replace "Claude Sonnet 4.6 / Claude Opus 4.7" with chosen Groq models. | trivial |

### Tests

| File | Change | Complexity |
|------|--------|------------|
| `spec/support/vcr.rb` | Line 10: filter `GROQ_API_KEY` not `ANTHROPIC_API_KEY`. | trivial |
| `spec/cassettes/*.yml` (4 files) | **Delete all.** Recorded against `api.anthropic.com` with Anthropic response shape. Re-record against `api.groq.com` after services are rewritten, or replace with updated stubs. | trivial |
| `spec/services/claude_chat_service_spec.rb` | **Rename → `groq_chat_service_spec.rb`**. `describe ClaudeExtractionService` → `GroqChatService`. Stub target: `ANTHROPIC_CLIENT` → `GROQ_CLIENT`, method `:messages` → `:chat`. Stub response: rewrite from Anthropic shape to OpenAI/Groq shape (see §Response Shape). | standard |
| `spec/services/claude_extraction_service_spec.rb` | **Rename → `groq_extraction_service_spec.rb`**. Same stub + shape rewrites. | standard |
| `spec/requests/api/v1/messages_spec.rb` | Lines 12, 43, 48: `ClaudeChatService` → `GroqChatService`. Return hash shape unchanged. | trivial |
| `spec/requests/api/v1/uploads_spec.rb` | Line 29: `ClaudeExtractionService` → `GroqExtractionService`. Return hash shape unchanged. | trivial |

---

## API Shape Changes

### Client call — before (Anthropic gem)

```ruby
ANTHROPIC_CLIENT.messages(
  parameters: {
    model:      ENV.fetch("CLAUDE_CHAT_MODEL", "claude-sonnet-4-6"),
    max_tokens: 2048,
    system:     Prompts::CHAT_SYSTEM_PROMPT,   # ← top-level, Anthropic-only
    messages:   history_for_api
  }
)
```

### Client call — after (ruby-openai → Groq)

```ruby
GROQ_CLIENT.chat(
  parameters: {
    model:      ENV.fetch("GROQ_CHAT_MODEL", "llama-3.3-70b-versatile"),
    max_tokens: 2048,
    messages:   [
      { role: "system", content: Prompts::CHAT_SYSTEM_PROMPT },  # ← injected here
      *history_for_api
    ]
  }
)
```

### Response shape — before (Anthropic)

```json
{
  "content": [
    { "type": "text", "text": "Assistant reply here" }
  ],
  "model": "claude-sonnet-4-6-20250514",
  "stop_reason": "end_turn"
}
```

`extract_text` currently walks `response["content"]` as an array of typed blocks.

### Response shape — after (Groq / OpenAI-compatible)

```json
{
  "choices": [
    { "message": { "role": "assistant", "content": "Assistant reply here" } }
  ],
  "model": "llama-3.3-70b-versatile",
  "usage": { "prompt_tokens": 120, "completion_tokens": 60 }
}
```

`extract_text` must be rewritten to `response.dig("choices", 0, "message", "content")`.

### Stub shape in service specs — before

```ruby
{
  "content" => [{ "type" => "text", "text" => "response text" }],
  "model"   => "claude-sonnet-4-6-20250514",
  "stop_reason" => "end_turn"
}
```

### Stub shape in service specs — after

```ruby
{
  "choices" => [{ "message" => { "role" => "assistant", "content" => "response text" } }],
  "model"   => "llama-3.3-70b-versatile"
}
```

---

## Critical Risks

### 1. Silent spec pass / production break
Current stubs encode Anthropic response shape. If `extract_text` is updated to parse Groq shape but stubs are not updated (or vice versa), specs pass against the wrong data while production fails on every real API call. **Both sides must change in the same commit.**

### 2. System prompt silently dropped
Groq ignores an unrecognised top-level `system:` param — no error, no warning. If the system prompt is not moved into the messages array, the model operates with no instructions. The `json_progress` fenced-block contract is never honoured; chat data collection returns empty `built_json` forever.

### 3. Prompt portability — needs smoke test
`JSON_PROGRESS_REGEX` and `JSON_BLOCK_REGEX` are case-sensitive and expect exactly ```` ```json_progress ```` and ```` ```json ````. If a Groq model emits ```` ```JSON ```` (uppercase), ```` ```json\n ```` (trailing space), or plain prose instead of a fence, the regex silently returns no matches and the chat flow never accumulates data. **Automated specs cannot catch this** — stubs return exactly what the regex expects. Manual smoke test against real Groq API required before shipping.

### 4. Context window
Groq's `llama-3.3-70b-versatile` supports 128k tokens — sufficient for chat (2048 output) and typical PDF extraction (4096 output). However, large DOCX files with dense text could hit limits. Verify against the largest real document in your test corpus.

### 5. `ANTHROPIC_CLIENT` `NameError` cascade
After renaming the initializer, any file that still references `ANTHROPIC_CLIENT` raises `NameError` at **load time** (not request time). This will crash the entire app on boot. Grep before shipping:
```sh
grep -r "ANTHROPIC_CLIENT" app/ spec/ config/
```

---

## Env Var Changes

| Remove | Add | Purpose |
|--------|-----|---------|
| `ANTHROPIC_API_KEY` | `GROQ_API_KEY` | API authentication |
| `CLAUDE_CHAT_MODEL` | `GROQ_CHAT_MODEL` | Model for chat turns (default: `llama-3.3-70b-versatile`) |
| `CLAUDE_EXTRACTION_MODEL` | `GROQ_EXTRACTION_MODEL` | Model for PDF/DOCX extraction (default: `llama-3.3-70b-versatile`) |

Update in: `.env.example`, Kamal secrets / deployment env, CI secrets, README.

---

## Recommended Model Mapping

| Role | Old | New (recommended) |
|------|-----|-------------------|
| Chat | `claude-sonnet-4-6` | `llama-3.3-70b-versatile` |
| Extraction | `claude-opus-4-7` | `llama-3.3-70b-versatile` |

Both use same model for simplicity. Swap to `mixtral-8x7b-32768` if cost matters more than quality.

---

## What Does NOT Change

- `app/services/prompts/chat_system_prompt.rb` — content is provider-agnostic
- `app/services/prompts/extraction_system_prompt.rb` — same
- `JSON_PROGRESS_REGEX` / `JSON_BLOCK_REGEX` — regex logic unchanged
- `extract_and_merge_json` — merge/persist logic unchanged
- `ClaudeExtractionService#call` return shape `{raw_json:, parsed:, validation:}` — unchanged
- `ClaudeChatService#call` return shape `{content:, built_json:}` — unchanged
- All LMS services (`LmsAuthService`, `LmsSubmissionService`) — unaffected
- All controllers except the two call sites noted above
- Frontend — no user-visible "Claude"/"Anthropic" strings confirmed in SPA components
- Auth, jobs, models, routes — entirely unaffected

---

## Suggested Implementation Order

1. Gem swap + initializer rename (`GROQ_CLIENT`) — boots without AI calls
2. Rewrite `groq_chat_service.rb` — new client call + `extract_text` + system prompt injection
3. Rewrite `groq_extraction_service.rb` — same pattern
4. Update controllers (2 trivial renames)
5. Update service specs — rename files, rewrite stubs to Groq shape
6. Delete old cassettes, update VCR config, update request specs
7. Update `.env.example` + README
8. Run full test suite — `bundle exec rspec`
9. Manual smoke test against real Groq API key for prompt portability
