# AIVA — Derived Build Plan
## Amendments to AIVA_BUILD_PLAN.md

**Date:** 2026-05-20
**Status:** APPROVED — build can start

---

## Decisions resolved before build

### M1 — attr_encrypted Rails 8 compatibility
**Resolution:** Proceed with `attr_encrypted ~4.0`. Risk accepted. If `bundle install` fails, swap to `lockbox` gem (same API surface).

### M2 — Claude model IDs
**Resolution:** Both models are ENV-configurable. Hardcoded defaults in code:

| ENV var | Default | Used in |
|---------|---------|---------|
| `CLAUDE_CHAT_MODEL` | `claude-sonnet-4-6` | ClaudeChatService |
| `CLAUDE_EXTRACTION_MODEL` | `claude-opus-4-7` | ClaudeExtractionService |

Update env var if Anthropic model ID changes without code deploy.

### M3 — LMS OAuth introspection response shape
**Resolution:** Assume RFC 7662 standard token introspection response. LMS must conform.

Expected shape:
```json
{
  "active": true,
  "sub": "user_123",
  "scope": "admin read write",
  "username": "john.doe",
  "email": "john@example.com"
}
```

Mapping:
- `active` → token validity check
- `sub` → `lms_user_id`
- `scope` → space-separated string; split and check against `AIVA_ADMIN_SCOPE_NAMES`
- All fields → stored in `aiva_sessions.user_metadata` (full payload)

`LmsAuthService` tries `sub` first for user_id, falls back to `user_id` field if `sub` absent (common LMS variance).

---

## Additions to Gem List

No changes. Original `AIVA_BUILD_PLAN.md` gem list stands.

## Additions to ENV vars

| Variable | Required | Default | Description |
|---|---|---|---|
| `CLAUDE_CHAT_MODEL` | No | `claude-sonnet-4-6` | Model for ClaudeChatService |
| `CLAUDE_EXTRACTION_MODEL` | No | `claude-opus-4-7` | Model for ClaudeExtractionService |

---

## Build start point

T01 — Rails app init. Full task order in `.team/backlog.md`.
