# AIVA — AI-powered Partner Onboarding Assistant
## Architecture & Build Plan

**Version:** 1.0 — Pre-implementation Reference
**Date:** 2026-05-20

---

## Table of Contents

1. [System Overview](#1-system-overview)
2. [Architecture Diagram](#2-architecture-diagram)
3. [Component Breakdown](#3-component-breakdown)
4. [Database Schema](#4-database-schema)
5. [Auth Flow](#5-auth-flow)
6. [API Reference](#6-api-reference)
7. [Phase-by-Phase Build Plan](#7-phase-by-phase-build-plan)
8. [Gem List](#8-gem-list)
9. [Environment Variables](#9-environment-variables)
10. [Key Decisions and Tradeoffs](#10-key-decisions-and-tradeoffs)

---

## 1. System Overview

AIVA is a Rails 8 API-only application that acts as an AI-powered assistant for onboarding new lending partners into an LMS (Lending Management System). It supports two operational modes:

- **Chat mode**: A multi-turn conversational interface powered by Claude Sonnet 4.6 that incrementally builds a partner ingestion JSON payload through guided Q&A.
- **File upload mode**: A document extraction pipeline powered by Claude Opus 4.7 that parses PDF or DOCX files to construct the same ingestion JSON payload automatically.

Once the JSON payload is complete and reviewed, AIVA submits it to the appropriate LMS instance via its admin ingestion API.

AIVA is **multi-tenant**: a single AIVA deployment serves multiple LMS instances, each identified by their host domain. Authentication is federated — users authenticate against their LMS instance, and AIVA validates that token via LMS's OAuth introspection endpoint before issuing its own short-lived JWT.

---

## 2. Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              AIVA SYSTEM                                     │
│                                                                               │
│  ┌──────────────────────┐          ┌────────────────────────────────────┐   │
│  │   React SPA (Vite)   │          │        Rails 8 API (AIVA)          │   │
│  │                      │  HTTPS   │                                    │   │
│  │  /auth/callback      │◄────────►│  POST /api/v1/auth/callback        │   │
│  │  /setup              │  JWT     │  POST /api/v1/auth/refresh         │   │
│  │  /setup/chat         │          │                                    │   │
│  │  /setup/upload       │          │  ┌──────────────────────────────┐  │   │
│  │  /setup/preview      │          │  │     ApplicationController    │  │   │
│  │  /admin              │          │  │   (JWT auth, tenant scope)   │  │   │
│  │  /admin/tenants      │          │  └──────────┬───────────────────┘  │   │
│  │  /admin/config       │          │             │                       │   │
│  └──────────────────────┘          │  ┌──────────▼───────────────────┐  │   │
│                                    │  │       Controllers             │  │   │
│                                    │  │  Auth, Conversations,        │  │   │
│                                    │  │  Uploads, Submissions,       │  │   │
│                                    │  │  Admin                       │  │   │
│                                    │  └──────────┬───────────────────┘  │   │
│                                    │             │                       │   │
│                                    │  ┌──────────▼───────────────────┐  │   │
│                                    │  │         Services              │  │   │
│                                    │  │  LmsAuthService               │  │   │
│                                    │  │  JwtService                   │  │   │
│                                    │  │  ClaudeChatService            │  │   │
│                                    │  │  ClaudeExtractionService      │  │   │
│                                    │  │  LmsSubmissionService         │  │   │
│                                    │  └──────────┬───────────────────┘  │   │
│                                    │             │                       │   │
│                                    │  ┌──────────▼───────────────────┐  │   │
│                                    │  │     PostgreSQL Database       │  │   │
│                                    │  │  lms_tenants, conversations,  │  │   │
│                                    │  │  messages, uploaded_files,    │  │   │
│                                    │  │  aiva_sessions                │  │   │
│                                    │  └──────────────────────────────┘  │   │
│                                    │                                    │   │
│                                    │  ┌──────────────────────────────┐  │   │
│                                    │  │     SolidQueue (Jobs)         │  │   │
│                                    │  │  RetentionCleanupJob          │  │   │
│                                    │  └──────────────────────────────┘  │   │
│                                    └────────────────────────────────────┘   │
│                                                                               │
└──────────────────────────────┬──────────────────────────┬────────────────────┘
                               │                          │
                 ┌─────────────▼────────────┐  ┌─────────▼──────────────────┐
                 │   Anthropic Claude API    │  │   LMS Instances (multiple) │
                 │                          │  │                            │
                 │  claude-sonnet-4-6        │  │  orange.lms.com            │
                 │    (chat mode)            │  │  vodafone.lms.com          │
                 │                          │  │  partner-x.lms.com         │
                 │  claude-opus-4-7          │  │                            │
                 │    (extraction mode)      │  │  POST /oauth/introspect    │
                 │                          │  │  POST /api/v1/admin/       │
                 └──────────────────────────┘  │       setup/ingest         │
                                               └────────────────────────────┘
```

### Data Flow — Chat Mode

```
User (React) ──POST /conversations──► Controller
                                         │
                                         ▼
                                   ClaudeChatService
                                         │
                              ┌──────────┼──────────┐
                              │          │          │
                          System      Previous   New user
                          prompt      messages   message
                              │          │          │
                              └──────────┴──────────┘
                                         │
                                         ▼
                                  Anthropic API
                                (claude-sonnet-4-6)
                                         │
                                         ▼
                               Assistant response
                               + updated built_json
                                         │
                                         ▼
                              Persist message + JSON
                                         │
                                         ▼
                              Return to React SPA
```

### Data Flow — File Upload Mode

```
User (React) ──POST /uploads──► Controller
                                    │
                              Save file to disk
                                    │
                                    ▼
                         ClaudeExtractionService
                                    │
                         ┌──────────┴──────────┐
                         │                     │
                    Read file              System prompt
                    content             (extraction schema)
                         │                     │
                         └──────────┬──────────┘
                                    │
                                    ▼
                             Anthropic API
                           (claude-opus-4-7)
                                    │
                                    ▼
                          Extracted JSON payload
                                    │
                                    ▼
                    Persist to conversation.built_json
                                    │
                                    ▼
                         Return extraction result
```

---

## 3. Component Breakdown

### 3.1 Rails Application Structure

```
aiva/
├── app/
│   ├── controllers/
│   │   └── api/
│   │       └── v1/
│   │           ├── auth_controller.rb
│   │           ├── conversations_controller.rb
│   │           ├── messages_controller.rb
│   │           ├── uploads_controller.rb
│   │           ├── submissions_controller.rb
│   │           └── admin/
│   │               ├── lms_tenants_controller.rb
│   │               └── config_controller.rb
│   ├── models/
│   │   ├── lms_tenant.rb
│   │   ├── conversation.rb
│   │   ├── message.rb
│   │   ├── uploaded_file.rb
│   │   └── aiva_session.rb
│   ├── services/
│   │   ├── lms_auth_service.rb
│   │   ├── jwt_service.rb
│   │   ├── claude_chat_service.rb
│   │   ├── claude_extraction_service.rb
│   │   └── lms_submission_service.rb
│   ├── jobs/
│   │   └── retention_cleanup_job.rb
│   ├── serializers/
│   │   ├── conversation_serializer.rb
│   │   ├── message_serializer.rb
│   │   ├── uploaded_file_serializer.rb
│   │   └── lms_tenant_serializer.rb
│   └── lib/
│       ├── ingestion_schema_validator.rb
│       └── file_content_extractor.rb
├── config/
│   ├── routes.rb
│   ├── database.yml
│   └── initializers/
│       ├── anthropic.rb
│       └── solid_queue.rb
├── db/
│   ├── migrate/
│   └── schema.rb
├── spec/
│   ├── controllers/
│   ├── services/
│   ├── models/
│   ├── jobs/
│   ├── factories/
│   └── support/
└── Gemfile
```

### 3.2 Controllers

**ApplicationController**
- Base for all API controllers
- `authenticate_request!` — verifies AIVA JWT, loads current session and tenant
- `require_admin!` — checks `is_admin` flag on session
- Standardized error response helpers (404, 401, 403, 422, 500)
- Sets `Current.session`, `Current.tenant`, `Current.user_id`

**Api::V1::AuthController**
- `GET #callback` — receives `token` + `lms_host` params, delegates to `LmsAuthService`, issues AIVA JWT
- `POST #refresh` — validates existing JWT, issues fresh one if session still valid

**Api::V1::ConversationsController**
- `POST #create` — creates conversation record, returns id + welcome message
- `GET #show` — returns conversation with all messages and current `built_json`
- `GET #json_preview` — returns `built_json` for the given conversation

**Api::V1::MessagesController**
- `POST #create` — appends user message, calls `ClaudeChatService`, persists assistant reply, returns response (with streaming support via SSE or chunked transfer)

**Api::V1::UploadsController**
- `POST #create` — receives multipart file, validates type/size, saves to disk, runs `ClaudeExtractionService`
- `GET #show` — returns upload status, `processed` flag, and extracted JSON if ready

**Api::V1::SubmissionsController**
- `POST #create` — validates `built_json` completeness, calls `LmsSubmissionService`, records response

**Api::V1::Admin::LmsTenantsController**
- Full CRUD for `LmsTenant` records. All actions guarded by `require_admin!`.

**Api::V1::Admin::ConfigController**
- `GET #show` — global AIVA config (retention defaults, version info)
- `PATCH #update` — update global config

### 3.3 Models

**LmsTenant**
- `has_many :conversations`, `has_many :aiva_sessions`
- Encrypted fields: `oauth_client_secret` (via `attr_encrypted`)
- Validation: `host` uniqueness, format
- Instance method: `introspect_url` — builds full introspection URL from `host` + `introspect_path`
- Instance method: `ingestion_url` — builds full ingestion URL

**Conversation**
- `belongs_to :lms_tenant`
- `has_many :messages`, `has_many :uploaded_files`
- UUID primary key
- Enum: `mode` (chat, upload), `status` (in_progress, completed, submitted, failed)
- `built_json` — JSONB column, validated against ingestion schema on submit
- `expires_at` computed from tenant's `retention_conversations_days`

**Message**
- `belongs_to :conversation`
- Enum: `role` (user, assistant, system)
- Ordered by `created_at` for conversation replay

**UploadedFile**
- `belongs_to :conversation`
- UUID primary key
- `storage_path` — absolute path to temp file on disk
- `processed` boolean, default false
- `expires_at` computed from tenant's `retention_uploads_days`

**AivaSession**
- `belongs_to :lms_tenant`
- UUID primary key
- Encrypted: `lms_token` (via `attr_encrypted`)
- `user_metadata` JSONB — stores the full introspect response payload
- `is_admin` boolean, set from introspect response scope check
- `expires_at` — computed from `JWT_EXPIRY` env var at session creation

### 3.4 Services

**LmsAuthService**

Responsibilities:
1. Validate `lms_host` against `lms_tenants` table (allowlist check)
2. Build introspection URL using tenant config
3. POST to `{lms_host}/oauth/introspect` with opaque token using Faraday
4. Parse introspection response — check `active: true`
5. Extract `user_id`, `scopes`, `user_metadata` from response
6. Determine `is_admin` from scopes (configurable scope name, default: `admin`)
7. Create or update `AivaSession` record
8. Return session object or raise descriptive error

Key considerations:
- Timeout on Faraday calls (connect: 2s, read: 5s)
- Retry once on network errors, never on 401/403
- Treat missing or inactive token as `UnauthorizedError`
- Treat unknown `lms_host` as `ForbiddenError` (not 404, to avoid host enumeration)

**JwtService**

Responsibilities:
1. `issue(session)` — encodes `{ session_id, tenant_id, user_id, is_admin, exp }` using `JWT_SECRET`
2. `verify(token)` — decodes and validates, raises on expiry or invalid signature
3. Algorithm: HS256

**ClaudeChatService**

Responsibilities:
1. Accept conversation record
2. Load all existing messages from DB as conversation history
3. Prepend system prompt
4. Append new user message
5. Call Anthropic SDK — `client.messages.create(model: "claude-sonnet-4-6", ...)`
6. Parse response, extract assistant text
7. Attempt JSON extraction from response — update `conversation.built_json` if Claude has output a JSON block
8. Persist assistant message to DB
9. Return assistant text

System prompt responsibilities:
- Explain the goal: collect all fields in the ingestion JSON schema
- Walk through sections in order: partner info → wallets → products → funding sources
- Instruct Claude to output a `JSON_PROGRESS` code block whenever a field is collected
- Include the full ingestion schema as reference

JSON extraction strategy:
- After each assistant response, scan for a fenced code block tagged `json_progress`
- Parse the JSON, merge with existing `built_json`
- Allows incremental building without requiring Claude to always output full JSON

**ClaudeExtractionService**

Responsibilities:
1. Accept `UploadedFile` record
2. Use `FileContentExtractor` to read raw text from PDF or DOCX
3. Build extraction prompt including full ingestion schema
4. Call Anthropic SDK — `client.messages.create(model: "claude-opus-4-7", ...)`
5. Parse response, extract JSON from response
6. Validate extracted JSON against `IngestionSchemaValidator`
7. Persist to `conversation.built_json`
8. Mark `uploaded_file.processed = true`
9. Return result hash `{ success:, built_json:, missing_fields:, raw_response: }`

**LmsSubmissionService**

Responsibilities:
1. Accept conversation record
2. Validate `built_json` is present and structurally complete
3. Build Faraday connection to `tenant.ingestion_url`
4. POST JSON with `Authorization: Bearer {lms_token}` from session
5. Parse response — 2xx means success, others raise `SubmissionError`
6. Update `conversation.status` to `submitted` or `failed`
7. Store `submission_response` JSONB on conversation
8. Return result

**FileContentExtractor** (lib class)

Responsibilities:
1. Accept file path and content type
2. Branch on PDF vs DOCX
3. For PDF: use `pdf-reader` gem — extract text page by page, concatenate
4. For DOCX: use `docx` gem — extract paragraph text
5. Return plain text string
6. Raise `UnsupportedFileTypeError` for anything else

**IngestionSchemaValidator** (lib class)

Responsibilities:
1. Accept a hash
2. Validate top-level keys: `partner`, `disburse_wallet`, `collection_wallet`, `products`, `funding_sources`
3. Validate each section has required fields
4. Return `{ valid: bool, missing_fields: [...], errors: [...] }`

**RetentionCleanupJob**

Responsibilities:
1. Runs on a schedule (daily via SolidQueue recurring config)
2. For each tenant with non-null retention settings:
   - Delete conversations where `expires_at < NOW()`
   - Delete uploaded_files where `expires_at < NOW()` (also remove from disk)
   - Delete aiva_sessions where `expires_at < NOW()`
3. Log counts of deleted records per tenant

### 3.5 React Frontend Components

**Auth flow:**
- `AuthCallback` page — reads `?token=` and `?lms_host=` from URL, POSTs to `/api/v1/auth/callback`, stores JWT in `sessionStorage`, redirects to `/setup`
- `AuthProvider` context — provides current user, JWT, refresh logic
- `PrivateRoute` — wraps protected routes, redirects to LMS OAuth if JWT missing/expired

**Setup flow:**
- `SetupHome` — mode selector: "Chat with AIVA" vs "Upload Document"
- `ChatSetup` — chat UI with message history, streaming text rendering, progress indicator showing which JSON sections are complete
- `UploadSetup` — drag-and-drop file upload, progress bar, extracted JSON preview
- `JsonPreview` — structured display of `built_json`, submit button

**Admin:**
- `AdminLayout` — admin-only wrapper, checks `is_admin` from JWT claims
- `TenantList` / `TenantForm` — CRUD for LMS tenants
- `ConfigPanel` — retention settings form

---

## 4. Database Schema

### 4.1 Full Migration Details

**lms_tenants**

```sql
CREATE TABLE lms_tenants (
  id                                      BIGSERIAL PRIMARY KEY,
  host                                    VARCHAR(255) NOT NULL,
  display_name                            VARCHAR(255) NOT NULL,
  oauth_client_id                         VARCHAR(255),
  encrypted_oauth_client_secret           TEXT,
  encrypted_oauth_client_secret_iv        TEXT,
  introspect_path                         VARCHAR(255) NOT NULL DEFAULT '/oauth/introspect',
  ingestion_endpoint                      VARCHAR(255) NOT NULL DEFAULT '/api/v1/admin/setup/ingest',
  retention_conversations_days            INTEGER DEFAULT NULL,
  retention_uploads_days                  INTEGER DEFAULT NULL,
  retention_sessions_days                 INTEGER DEFAULT NULL,
  created_at                              TIMESTAMP NOT NULL,
  updated_at                              TIMESTAMP NOT NULL,

  CONSTRAINT lms_tenants_host_unique UNIQUE (host)
);

CREATE INDEX idx_lms_tenants_host ON lms_tenants(host);
```

Notes:
- `host` stores just the domain, e.g. `orange.lms.com`, no scheme
- `retention_*_days = NULL` means retain forever (no expiry set)

**conversations**

```sql
CREATE TABLE conversations (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  lms_tenant_id         BIGINT NOT NULL REFERENCES lms_tenants(id),
  lms_user_id           VARCHAR(255) NOT NULL,
  mode                  VARCHAR(20) NOT NULL CHECK (mode IN ('chat', 'upload')),
  status                VARCHAR(20) NOT NULL DEFAULT 'in_progress'
                          CHECK (status IN ('in_progress', 'completed', 'submitted', 'failed')),
  built_json            JSONB DEFAULT '{}',
  submission_response   JSONB DEFAULT NULL,
  expires_at            TIMESTAMP DEFAULT NULL,
  created_at            TIMESTAMP NOT NULL,
  updated_at            TIMESTAMP NOT NULL
);

CREATE INDEX idx_conversations_tenant ON conversations(lms_tenant_id);
CREATE INDEX idx_conversations_user ON conversations(lms_user_id);
CREATE INDEX idx_conversations_expires_at ON conversations(expires_at)
  WHERE expires_at IS NOT NULL;
CREATE INDEX idx_conversations_built_json ON conversations USING gin(built_json);
```

**messages**

```sql
CREATE TABLE messages (
  id                BIGSERIAL PRIMARY KEY,
  conversation_id   UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  role              VARCHAR(20) NOT NULL CHECK (role IN ('user', 'assistant', 'system')),
  content           TEXT NOT NULL,
  created_at        TIMESTAMP NOT NULL
);

CREATE INDEX idx_messages_conversation ON messages(conversation_id, created_at);
```

Notes:
- No `updated_at` — messages are immutable once written
- CASCADE delete: removing a conversation removes all its messages

**uploaded_files**

```sql
CREATE TABLE uploaded_files (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id     UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  original_filename   VARCHAR(500) NOT NULL,
  content_type        VARCHAR(100) NOT NULL,
  file_size           BIGINT NOT NULL,
  storage_path        TEXT NOT NULL,
  processed           BOOLEAN NOT NULL DEFAULT FALSE,
  expires_at          TIMESTAMP DEFAULT NULL,
  created_at          TIMESTAMP NOT NULL
);

CREATE INDEX idx_uploaded_files_conversation ON uploaded_files(conversation_id);
CREATE INDEX idx_uploaded_files_expires_at ON uploaded_files(expires_at)
  WHERE expires_at IS NOT NULL;
```

**aiva_sessions**

```sql
CREATE TABLE aiva_sessions (
  id                            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  lms_tenant_id                 BIGINT NOT NULL REFERENCES lms_tenants(id),
  lms_user_id                   VARCHAR(255) NOT NULL,
  encrypted_lms_token           TEXT,
  encrypted_lms_token_iv        TEXT,
  user_metadata                 JSONB DEFAULT '{}',
  is_admin                      BOOLEAN NOT NULL DEFAULT FALSE,
  expires_at                    TIMESTAMP NOT NULL,
  created_at                    TIMESTAMP NOT NULL
);

CREATE INDEX idx_aiva_sessions_tenant_user ON aiva_sessions(lms_tenant_id, lms_user_id);
CREATE INDEX idx_aiva_sessions_expires_at ON aiva_sessions(expires_at);
```

### 4.2 Relationships Summary

```
LmsTenant (1) ──── (many) AivaSession
LmsTenant (1) ──── (many) Conversation
Conversation (1) ── (many) Message
Conversation (1) ── (many) UploadedFile
```

---

## 5. Auth Flow

### 5.1 Initial Authentication (LMS → AIVA)

```
Step 1: LMS redirects user browser to AIVA

  GET https://aiva.example.com/auth/callback
      ?token=OPAQUE_TOKEN_FROM_LMS
      &lms_host=orange.lms.com

  → React SPA receives this on /auth/callback route
  → Extracts params, POSTs to Rails API

Step 2: React SPA calls AIVA API

  POST /api/v1/auth/callback
  Body: { token: "OPAQUE_TOKEN", lms_host: "orange.lms.com" }
  (No auth header yet — this is the bootstrap call)

Step 3: LmsAuthService — allowlist check

  SELECT * FROM lms_tenants WHERE host = 'orange.lms.com'
  → If not found: return 403 Forbidden (generic message, not "not found")
  → If found: proceed with tenant record

Step 4: LmsAuthService — token introspection

  POST https://orange.lms.com/oauth/introspect
  Headers: Authorization: Basic base64(client_id:client_secret)
  Body: { token: "OPAQUE_TOKEN" }

  → If network error: return 502 Bad Gateway
  → If response.active == false: return 401 Unauthorized
  → If 2xx with active == true: extract user_id, scopes, metadata

Step 5: Determine admin status

  admin_scopes = ["admin", "aiva_admin"]  (configurable)
  is_admin = (response_scopes & admin_scopes).any?

Step 6: Create or update AivaSession

  AivaSession.find_or_initialize_by(
    lms_tenant_id: tenant.id,
    lms_user_id: user_id
  )
  session.lms_token = opaque_token (encrypted)
  session.user_metadata = introspect_payload
  session.is_admin = is_admin
  session.expires_at = Time.current + JWT_EXPIRY
  session.save!

Step 7: Issue AIVA JWT

  JwtService.issue({
    session_id: session.id,
    tenant_id:  tenant.id,
    user_id:    user_id,
    is_admin:   is_admin,
    exp:        session.expires_at.to_i
  })

Step 8: Return to React SPA

  HTTP 200
  {
    "token": "eyJhbGci...",
    "expires_at": "2026-05-21T06:00:00Z",
    "user": {
      "id": "user_123",
      "name": "John Doe",
      "is_admin": false
    }
  }

Step 9: React SPA stores JWT

  sessionStorage.setItem('aiva_token', jwt)
  → Redirect to /setup
```

### 5.2 Subsequent Authenticated Requests

```
Step 1: React SPA includes JWT in every API request

  GET /api/v1/conversations/abc-123
  Authorization: Bearer eyJhbGci...

Step 2: ApplicationController#authenticate_request!

  token = request.headers['Authorization']&.split(' ')&.last
  payload = JwtService.verify(token)
  → Raises JWT::ExpiredSignature → 401
  → Raises JWT::DecodeError → 401

Step 3: Load session and tenant

  Current.session = AivaSession.find(payload['session_id'])
  Current.tenant  = Current.session.lms_tenant
  Current.user_id = payload['user_id']
  Current.is_admin = payload['is_admin']

  → If session not found (deleted by cleanup): 401
  → If session.expires_at < Time.current: 401

Step 4: Tenant scoping

  All subsequent DB queries automatically scoped:
  Conversation.where(lms_tenant_id: Current.tenant.id, lms_user_id: Current.user_id)
```

### 5.3 JWT Refresh

```
Step 1: React detects token expiry (from exp claim or 401 response)

Step 2: POST /api/v1/auth/refresh
        Authorization: Bearer OLD_JWT (within grace period)

  - AIVA verifies JWT with clock skew leeway (60s)
  - Trusts existing DB session if not expired
  - Issues new JWT with fresh exp
  - Returns new token
```

### 5.4 Admin Access

```
Admin check in require_admin! before_action:

  def require_admin!
    unless Current.is_admin
      render json: { error: "Forbidden" }, status: :forbidden
    end
  end

is_admin derived at login time from LMS OAuth scopes.
Admins use same auth flow — no separate login endpoint.
```

---

## 6. API Reference

### 6.1 Auth Endpoints

**POST /api/v1/auth/callback**

No auth required.

Request:
```json
{
  "token": "opaque_lms_token",
  "lms_host": "orange.lms.com"
}
```

Response 200:
```json
{
  "token": "eyJhbGciOiJIUzI1NiJ9...",
  "expires_at": "2026-05-21T06:00:00Z",
  "user": {
    "id": "lms_user_123",
    "name": "Jane Smith",
    "email": "jane@partner.com",
    "is_admin": false
  }
}
```

Errors: 400 (missing params), 401 (invalid/inactive token), 403 (unknown host), 502 (LMS unreachable)

---

**POST /api/v1/auth/refresh**

Auth: Bearer JWT required.

Response 200: Same shape as callback response with updated `token` and `expires_at`.

---

### 6.2 Conversation Endpoints

**POST /api/v1/conversations**

Request:
```json
{ "mode": "chat" }
```

Response 201:
```json
{
  "id": "uuid",
  "mode": "chat",
  "status": "in_progress",
  "built_json": {},
  "messages": [
    {
      "id": 1,
      "role": "assistant",
      "content": "Hello! I'm AIVA. Let's get your new partner set up...",
      "created_at": "2026-05-20T10:00:00Z"
    }
  ],
  "created_at": "2026-05-20T10:00:00Z"
}
```

---

**GET /api/v1/conversations/:id**

Response 200:
```json
{
  "id": "uuid",
  "mode": "chat",
  "status": "in_progress",
  "built_json": { "partner": { "name": "Orange Finance" } },
  "messages": [...],
  "expires_at": null,
  "created_at": "2026-05-20T10:00:00Z",
  "updated_at": "2026-05-20T10:05:00Z"
}
```

---

**POST /api/v1/conversations/:id/messages**

Request:
```json
{ "content": "The partner name is Orange Finance and it operates in Kenya." }
```

Response 200:
```json
{
  "message": {
    "id": 5,
    "role": "assistant",
    "content": "Great! I've noted Orange Finance in Kenya. Now, does this partner set currency manually or use the system default?",
    "created_at": "2026-05-20T10:06:00Z"
  },
  "built_json": {
    "partner": {
      "name": "Orange Finance",
      "country": "KE"
    }
  },
  "status": "in_progress"
}
```

Streaming: if `Accept: text/event-stream`, returns SSE chunks.

---

**GET /api/v1/conversations/:id/json_preview**

Response 200:
```json
{
  "built_json": { ... },
  "complete": false,
  "missing_fields": ["products", "funding_sources"]
}
```

---

### 6.3 Upload Endpoints

**POST /api/v1/uploads**

Content-Type: multipart/form-data. Fields: `file` (binary), `conversation_id` (optional).

Response 202:
```json
{
  "upload_id": "uuid",
  "conversation_id": "uuid",
  "status": "processing",
  "original_filename": "partner_setup.pdf",
  "file_size": 204800
}
```

---

**GET /api/v1/uploads/:id**

Response 200:
```json
{
  "id": "uuid",
  "conversation_id": "uuid",
  "original_filename": "partner_setup.pdf",
  "processed": true,
  "status": "completed",
  "built_json": { ... },
  "missing_fields": ["disburse_wallet.pin", "collection_wallet.pin"],
  "created_at": "2026-05-20T10:00:00Z"
}
```

---

### 6.4 Submission Endpoint

**POST /api/v1/submissions**

Request:
```json
{ "conversation_id": "uuid" }
```

Response 200:
```json
{
  "conversation_id": "uuid",
  "status": "submitted",
  "lms_response": {
    "partner_id": "new_partner_001",
    "message": "Partner setup completed successfully"
  }
}
```

Errors: 422 (JSON incomplete), 502 (LMS unreachable), 422 (LMS rejected payload)

---

### 6.5 Admin Endpoints

All require `is_admin: true` in JWT.

**GET /api/v1/admin/lms_tenants**

Response 200:
```json
{
  "tenants": [
    {
      "id": 1,
      "host": "orange.lms.com",
      "display_name": "Orange Finance LMS",
      "introspect_path": "/oauth/introspect",
      "ingestion_endpoint": "/api/v1/admin/setup/ingest",
      "retention_conversations_days": 30,
      "retention_uploads_days": 7,
      "retention_sessions_days": 1,
      "created_at": "2026-01-01T00:00:00Z"
    }
  ]
}
```

Note: `oauth_client_secret` is never included in responses.

---

**POST /api/v1/admin/lms_tenants**

Request:
```json
{
  "host": "vodafone.lms.com",
  "display_name": "Vodafone LMS",
  "oauth_client_id": "aiva_client",
  "oauth_client_secret": "secret_value",
  "introspect_path": "/oauth/introspect",
  "ingestion_endpoint": "/api/v1/admin/setup/ingest",
  "retention_conversations_days": 30
}
```

Response 201: Tenant object (without secret).

**PATCH /api/v1/admin/lms_tenants/:id** — Partial update.

**DELETE /api/v1/admin/lms_tenants/:id** — Response 204.

---

**GET /api/v1/admin/config**

Response 200:
```json
{
  "aiva_version": "1.0.0",
  "default_jwt_expiry_hours": 8,
  "supported_upload_types": ["application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"],
  "max_upload_size_mb": 20,
  "claude_chat_model": "claude-sonnet-4-6",
  "claude_extraction_model": "claude-opus-4-7"
}
```

---

### 6.6 Error Response Shape

```json
{
  "error": {
    "code": "UNAUTHORIZED",
    "message": "Token is invalid or has expired.",
    "details": {}
  }
}
```

---

## 7. Phase-by-Phase Build Plan

### Phase 1: Foundation

**Goal**: Working Rails 8 API app with database, auth plumbing, and basic health check.

**Tasks:**

1. **Rails app initialization**
   - `rails new aiva --api --database=postgresql --skip-test`
   - Set Ruby version: `.ruby-version` → `3.4.x`
   - Configure `config/database.yml` for dev/test/prod

2. **Gemfile setup**
   - Add all Phase 1 gems (pg, puma, jwt, attr_encrypted, faraday, rspec-rails, factory_bot_rails, shoulda-matchers, webmock)
   - Run `bundle install`

3. **Database migrations — all tables**
   - Enable `pgcrypto` extension for `gen_random_uuid()`
   - Migration for `lms_tenants`
   - Migration for `conversations`
   - Migration for `messages`
   - Migration for `uploaded_files`
   - Migration for `aiva_sessions`

4. **Models + validations**
   - `LmsTenant`: validations, `attr_encrypted` for `oauth_client_secret`, `introspect_url` method
   - `AivaSession`: validations, `attr_encrypted` for `lms_token`
   - `Conversation`: enums, `expires_at` callback
   - `Message`: enum, scopes
   - `UploadedFile`: validations, `expires_at` callback

5. **Auth services**
   - Implement `JwtService` — `issue` and `verify` with proper error handling
   - Implement `LmsAuthService` — introspect call via Faraday, session creation
   - Unit test both services with WebMock stubs

6. **AuthController**
   - `GET /api/v1/auth/callback`
   - `POST /api/v1/auth/refresh`

7. **ApplicationController base**
   - `authenticate_request!` before_action
   - `require_admin!` helper
   - Error handling and response helpers
   - `Current` attributes setup

8. **Routes skeleton**
   - Define all routes (even controllers not yet implemented)
   - Health check: `GET /health → { status: "ok" }`

9. **CORS configuration**
   - `rack-cors` gem
   - Allow React SPA origin (configurable via ENV)

10. **Test scaffolding**
    - RSpec configuration
    - FactoryBot factories for all models
    - Shared request spec helpers

**Deliverable**: App boots, migrations run, auth endpoints work, JWT issues and verifies correctly.

---

### Phase 2: Chat Mode

**Goal**: Full multi-turn chat conversation with Claude Sonnet, incremental JSON building.

**Tasks:**

1. **Anthropic gem integration**
   - Add `anthropic` gem
   - Create `config/initializers/anthropic.rb` — initialize client with `ANTHROPIC_API_KEY`

2. **System prompt design**
   - Write chat system prompt covering: introduction, field collection order, JSON progress output format, completion signal
   - Include full ingestion schema as reference within the prompt

3. **ClaudeChatService implementation**
   - Message history loading
   - System prompt prepending
   - Anthropic API call
   - JSON extraction from response (scan for `json_progress` code blocks)
   - Merge extracted JSON with `built_json`
   - Persist assistant message
   - Return structured result

4. **ConversationsController**
   - `POST #create` — create conversation, generate welcome message
   - `GET #show` — return conversation with messages
   - `GET #json_preview` — return built_json + completeness check

5. **MessagesController**
   - `POST #create` — validate input, call ClaudeChatService, return response
   - SSE streaming support via ActionController::Live if `Accept: text/event-stream`

6. **IngestionSchemaValidator**
   - Define required fields per section
   - `validate(json)` returns `{ valid:, missing_fields:, errors: }`

7. **Request specs**
   - Test conversation creation
   - Test message sending with WebMock-stubbed Anthropic calls
   - Test JSON extraction and merging
   - Test schema validation

**Deliverable**: Chat mode fully functional — can converse, incrementally build JSON, preview it.

---

### Phase 3: File Upload Mode

**Goal**: PDF/DOCX upload with Claude Opus extraction pipeline.

**Tasks:**

1. **File upload infrastructure**
   - Configure upload directory (ENV: `UPLOAD_STORAGE_PATH`, default: `tmp/uploads`)
   - File size limit configurable via `MAX_UPLOAD_SIZE_MB`

2. **FileContentExtractor**
   - Add `pdf-reader` and `docx` gems
   - PDF extraction: `PdfReader` page iteration
   - DOCX extraction: paragraph concatenation
   - Raise `UnsupportedFileTypeError` for other types
   - Unit test with sample fixtures

3. **ClaudeExtractionService**
   - Build extraction system prompt (single-shot, schema-focused)
   - Call `FileContentExtractor`
   - Anthropic API call with `claude-opus-4-7`
   - Parse and validate extracted JSON
   - Update conversation and uploaded_file records
   - Return `{ success:, built_json:, missing_fields:, error: }`

4. **UploadsController**
   - `POST #create` — validate file, save to disk, run extraction service
   - `GET #show` — return upload status

5. **Security hardening for uploads**
   - Validate `content_type` (whitelist: PDF, DOCX only)
   - Validate file extension matches content type
   - Sanitize `original_filename` before storage
   - Store files outside public/
   - Generate UUID-based storage filename

6. **Request specs**
   - Test upload with multipart form data
   - WebMock stub for Anthropic extraction call
   - Test unsupported file type rejection
   - Test size limit enforcement

**Deliverable**: File upload mode functional — upload PDF/DOCX, get extracted JSON back.

---

### Phase 4: LMS Submission

**Goal**: Submit built JSON to LMS ingestion endpoint.

**Tasks:**

1. **LmsSubmissionService**
   - Retrieve conversation's `built_json`
   - Validate completeness via `IngestionSchemaValidator`
   - Retrieve session's encrypted `lms_token` for auth header
   - Faraday POST to `tenant.ingestion_url`
   - Handle success/failure, update conversation status

2. **SubmissionsController**
   - `POST #create` — find conversation, validate ownership, call submission service

3. **LMS ingestion endpoint stub**
   - `AIVA_STUB_LMS_SUBMISSION=true` ENV flag
   - When stubbed, simulate success response with fake partner_id

4. **Error handling**
   - Partial submission (LMS 422 with field errors) — surface to user
   - Network timeout — clear error message
   - Double submission prevention (check conversation status)

5. **Request specs**
   - Test successful submission with stub
   - Test validation failure (incomplete JSON)
   - Test LMS rejection (mocked 422)
   - Test double-submission prevention

**Deliverable**: End-to-end flow works — chat/upload → review → submit to LMS.

---

### Phase 5: Admin Panel APIs

**Goal**: Super-admin tenant management and config endpoints.

**Tasks:**

1. **Admin::LmsTenantsController**
   - Full CRUD
   - `require_admin!` on all actions
   - Never return `oauth_client_secret` in responses
   - Allow partial PATCH

2. **Admin::ConfigController**
   - Global config read/write

3. **LmsTenantSerializer**
   - Explicit field whitelist — never includes secret fields

4. **Input validation for tenant creation/update**
   - `host` must be valid domain format
   - `oauth_client_id` and `oauth_client_secret` required on create
   - `retention_*_days` must be positive integer or null

5. **Request specs**
   - Test all CRUD operations
   - Test non-admin rejected (403)
   - Test secret field not returned in responses
   - Test domain format validation

**Deliverable**: Admin can manage LMS tenants via API.

---

### Phase 6: React SPA Frontend

**Goal**: Complete Vite + React frontend for chat, upload, preview, and admin flows.

**Tasks:**

1. **Project setup**
   - `npm create vite@latest aiva-frontend -- --template react-ts`
   - Add: `axios`, `react-router-dom`, `react-query`, `zustand`
   - CSS: Tailwind CSS

2. **API client layer**
   - `src/api/client.ts` — Axios instance with JWT interceptor, refresh logic
   - Type-safe API hooks per resource

3. **Auth flow implementation**
   - `AuthCallback` page — parse URL params, call `/auth/callback`, store token, redirect
   - `AuthProvider` context with `useAuth()` hook
   - Token stored in `sessionStorage`
   - Axios interceptors for auth headers and 401 refresh

4. **Chat UI**
   - Message list with auto-scroll
   - Input field + send button
   - Loading indicator while awaiting Claude response
   - JSON progress sidebar — shows which sections are collected

5. **Upload UI**
   - Drag-and-drop zone
   - Upload progress bar
   - Processing spinner with status polling (`GET /uploads/:id` every 2s)
   - Display extracted JSON + missing fields

6. **JSON Preview and Submit**
   - Render `built_json` as structured display
   - Submit button with confirmation dialog
   - Display LMS response on success/failure

7. **Admin panel**
   - Route guard: redirect non-admins to `/setup`
   - Tenant list table with edit/delete
   - Add/Edit tenant form
   - Config panel for retention settings

**Deliverable**: Complete SPA that talks to all AIVA API endpoints.

---

### Phase 7: Retention Cleanup and Background Jobs

**Goal**: Scheduled data cleanup respecting per-tenant retention policies.

**Tasks:**

1. **SolidQueue configuration**
   - `config/queue.yml` — queues: `default`, `cleanup`
   - Recurring job in `config/recurring.yml`: `RetentionCleanupJob` daily at 02:00 UTC

2. **RetentionCleanupJob implementation**
   - Query all tenants
   - For each: compute cutoff dates, delete expired records
   - For uploaded_files: also delete from disk (`File.delete(storage_path)`)
   - Log counts per tenant
   - Wrap each tenant in rescue — one failure should not stop others

3. **`expires_at` population on record creation**
   - `Conversation#before_create`: set `expires_at` if tenant retention is set
   - `UploadedFile#before_create`: same

4. **File cleanup safety**
   - Verify `storage_path` is within `UPLOAD_STORAGE_PATH` directory before deletion
   - Reject paths containing `..`

5. **Rake task**: `rails cleanup:retention` for manual runs

**Deliverable**: Automated daily cleanup with configurable per-tenant retention.

---

### Phase 8: Polish, Error Handling, and Tests

**Goal**: Production-ready robustness, comprehensive tests, operational readiness.

**Tasks:**

1. **Comprehensive test coverage**
   - Target: 90%+ on services, 80%+ overall
   - Complete request specs, VCR cassettes for Anthropic calls, model specs, job specs

2. **Error handling audit**
   - Review every external call (Anthropic, LMS introspect, LMS submit)
   - Faraday retry middleware with backoff for transient errors
   - Request timeout configuration for all external calls

3. **Logging and observability**
   - Structured JSON logging with `lograge`
   - Log: auth attempts, Claude API calls (model, token count), LMS submissions, cleanup results
   - Never log: tokens, secrets, JWT payloads, raw file contents

4. **Security hardening**
   - `Rack::Attack` rate limiting on auth endpoints
   - `X-Request-Id` header propagation
   - `Strict-Transport-Security` in production
   - Validate file paths within allowed directory

5. **Performance**
   - N+1 prevention: `includes` on conversation show
   - Pagination for admin list endpoints

6. **Documentation**
   - `README.md` — setup, local dev, env vars, running tests
   - `docs/api.md` — API reference
   - `docs/deployment.md` — production setup guide

7. **Production configuration**
   - `Procfile` for Puma + SolidQueue worker
   - `config/puma.rb` with worker/thread settings

**Deliverable**: Production-ready application.

---

## 8. Gem List

```ruby
source 'https://rubygems.org'
ruby '3.4.x'

# Framework
gem 'rails', '~> 8.0'
gem 'pg', '~> 1.5'
gem 'puma', '~> 6.0'

# Auth
gem 'jwt', '~> 2.8'
gem 'attr_encrypted', '~> 4.0'   # AES-256-GCM encryption for secrets at rest

# AI
gem 'anthropic', '~> 0.3'        # Official Anthropic Ruby SDK

# HTTP Client
gem 'faraday', '~> 2.9'
gem 'faraday-retry', '~> 2.2'

# File Processing
gem 'pdf-reader', '~> 2.12'      # Pure-Ruby PDF text extraction
gem 'docx', '~> 0.8'             # DOCX paragraph extraction

# Background Jobs
gem 'solid_queue'                 # Rails 8 default, PostgreSQL-backed, no Redis needed

# API
gem 'rack-cors', '~> 2.0'        # CORS for React SPA cross-origin calls

# Security
gem 'rack-attack', '~> 6.7'      # Rate limiting for auth endpoints

# Observability
gem 'lograge', '~> 0.14'         # Structured single-line request logging

group :development, :test do
  gem 'rspec-rails', '~> 6.1'
  gem 'factory_bot_rails', '~> 6.4'
  gem 'faker', '~> 3.3'
  gem 'rubocop-rails-omakase', require: false
end

group :test do
  gem 'shoulda-matchers', '~> 6.2'
  gem 'webmock', '~> 3.23'
  gem 'vcr', '~> 6.2'
  gem 'simplecov', require: false
  gem 'timecop', '~> 0.9'
end

group :development do
  gem 'annotate', '~> 3.2'
end
```

---

## 9. Environment Variables

| Variable | Required | Default | Description |
|---|---|---|---|
| `DATABASE_URL` | Yes | — | PostgreSQL connection string |
| `ANTHROPIC_API_KEY` | Yes | — | Anthropic API key. Never logged. |
| `JWT_SECRET` | Yes | — | Min 32-char random string for HS256 JWT signing |
| `JWT_EXPIRY` | No | `8h` | AIVA JWT lifetime. Parsed as `8h`, `30m`, `1d` |
| `AIVA_BASE_URL` | Yes | — | AIVA's own public URL (e.g. `https://aiva.example.com`) |
| `RAILS_ENV` | No | `development` | Standard Rails environment |
| `RAILS_MASTER_KEY` | Yes (prod) | — | Rails credentials master key |
| `UPLOAD_STORAGE_PATH` | No | `tmp/uploads` | Absolute path for uploaded file storage |
| `MAX_UPLOAD_SIZE_MB` | No | `20` | Maximum file upload size in MB |
| `AIVA_STUB_LMS_SUBMISSION` | No | `false` | Bypass real LMS submission (dev/test only) |
| `AIVA_ADMIN_SCOPE_NAMES` | No | `admin,aiva_admin` | LMS OAuth scopes that grant AIVA admin access |
| `CORS_ORIGINS` | Yes | — | Comma-separated allowed origins for React SPA |
| `WEB_CONCURRENCY` | No | `2` | Puma worker count |
| `RAILS_MAX_THREADS` | No | `5` | Puma thread count per worker |

---

## 10. Key Decisions and Tradeoffs

### 10.1 Multi-tenancy: Shared Schema

**Decision**: Shared schema with `lms_tenant_id` foreign keys.

**Rationale**: AIVA serves a modest number of LMS instances. Shared schema keeps codebase simple. Every data access is scoped through `Current.tenant`. Migration to schema-per-tenant is straightforward if compliance requires it.

**Risk**: Bug in tenant scoping could expose cross-tenant data. Mitigated by consistent `Current.tenant` use in all queries and integration tests verifying cross-tenant access is blocked.

---

### 10.2 JWT vs Session Cookies

**Decision**: JWT issued by AIVA, stored in `sessionStorage`.

**Rationale**: API-only service with SPA frontend. Cookie-based sessions work poorly across origins. `sessionStorage` (vs `localStorage`) reduces XSS persistence risk — token clears on tab close.

**Tradeoff**: JWT cannot be revoked before expiry without a blocklist. Mitigated by short expiry (8h), DB session record that can be deleted, and expiry check in `authenticate_request!`.

---

### 10.3 Synchronous Extraction (MVP → Async later)

**Decision**: File extraction runs synchronously in Phase 3 MVP; async via SolidQueue in Phase 7.

**Rationale**: Synchronous is simpler. Claude Opus extraction for a typical document takes 5–30s — acceptable for MVP.

**Migration path**: `POST /uploads` returns 202. Move extraction to `ExtractionJob.perform_later(upload_id)`. Polling on `GET /uploads/:id` handles both cases already.

---

### 10.4 Streaming Chat Responses

**Decision**: SSE via `Accept: text/event-stream` header as opt-in.

**Rationale**: Claude responses can be verbose. Streaming improves perceived latency. SSE is simpler than WebSockets for one-directional push. Non-streaming path remains as fallback.

**Requirement**: ActionController::Live needs sufficient Puma threads. Nginx must have SSE-compatible timeout settings.

---

### 10.5 Claude Model Selection

**Decision**: `claude-sonnet-4-6` for chat, `claude-opus-4-7` for document extraction.

**Rationale**: Chat runs on every turn — Sonnet is faster and cheaper. Extraction is a single complex one-shot task — Opus provides better accuracy on dense financial documents.

**Note**: Model names should be configurable via ENV — not hardcoded.

---

### 10.6 Local Disk File Storage

**Decision**: Local disk (`tmp/`) for MVP. S3-compatible storage as defined upgrade path.

**Rationale**: Zero external dependencies, fast for small files. `storage_path` column can store either a local path or S3 key — only `FileContentExtractor` and cleanup job need updating.

**Limitation**: Does not work with multi-server deployments. Acceptable for single-server MVP.

---

### 10.7 Incremental JSON Building (Chat) vs Single Extraction (Upload)

**Decision**: Two distinct strategies unified in `built_json` JSONB column.

- Chat: Claude emits `json_progress` code blocks per section; AIVA merges incrementally
- Upload: Claude extracts everything in single call; produces complete (or near-complete) JSON

**Merge strategy**: Latest Claude output is authoritative for its sections. Never remove sections once set unless explicitly reset.

---

### 10.8 SolidQueue vs Sidekiq

**Decision**: SolidQueue (Rails 8 default, PostgreSQL-backed).

**Rationale**: AIVA already depends on PostgreSQL. No additional infrastructure needed. More than adequate for AIVA's job volume (daily cleanup, occasional async extractions).

**Tradeoff**: At very high job volume, PostgreSQL polling has higher latency than Redis. Not a concern for this use case.

---

### 10.9 Hard Delete for Cleanup

**Decision**: Hard deletes for all retention cleanup operations.

**Rationale**: Retention policy purpose is data minimization. Soft deletes with `deleted_at` defeat this for compliance. AIVA is a transient setup tool — the valuable artifact is the submitted LMS configuration, not the AIVA conversation.

---

## Ingestion JSON Schema Reference

```json
{
  "partner": {
    "name": "orange",
    "country": "IN",
    "set_currency_manually": "no",
    "enable_kyc": "no",
    "excise_fee_type": "inclusive",
    "excise_fee": "2",
    "vat_fee_type": "inclusive",
    "vat_fee": "2",
    "display_name": "YABX",
    "file_storage_service": "system_storage",
    "logo": "SKIP",
    "favicon": "SKIP"
  },
  "disburse_wallet": {
    "name": "Disbursement",
    "mno_type": "Mobiquity",
    "msisdn": "9134512345",
    "pin": "12345"
  },
  "collection_wallet": {
    "name": "Collection",
    "mno_type": "Mobiquity",
    "msisdn": "9134512345",
    "pin": "12345"
  },
  "products": [
    {
      "product_type": "Bullet Loan",
      "name": "Orange Loans",
      "closure_adjustment_amount": 0,
      "product_variant": [
        {
          "name": "30day",
          "min_loan_amount": 100,
          "max_loan_amount": 100000,
          "balance_round_off_type": "Round-up",
          "loan_duration": 30,
          "duration_unit": "day"
        }
      ]
    }
  ],
  "funding_sources": [
    {
      "description": "Test Funding 1",
      "required_rate_of_return": 0.10,
      "product_name": "Orange Loans",
      "has_bank_funds_record": "true",
      "bank_transfer_reference": "cecjwebjbjek123",
      "bank_transfer_amount": "1000000",
      "has_transfer_record": "true",
      "fund_transfer_reference": "whiuevui1234",
      "fund_transfer_amount": 100000
    }
  ]
}
```
