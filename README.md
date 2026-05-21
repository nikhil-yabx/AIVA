# AIVA

AIVA is a Rails 8 API-only application backed by a React SPA that assists LMS operators in onboarding new lending partners. It offers two ways to build the partner ingestion JSON: a multi-turn Groq llama-3.3-70b-versatile chat that fills the payload incrementally, and a PDF/DOCX upload pipeline that extracts the same payload in one shot via Groq llama-3.3-70b-versatile. Once the JSON is reviewed, AIVA submits it to the target LMS instance's admin ingestion API. AIVA is multi-tenant — one deployment serves multiple LMS instances, each authenticated through its own OAuth introspection endpoint.

## Prerequisites

- Ruby 3.3.5
- Node 20 or newer
- PostgreSQL 14 or newer
- Bundler (`gem install bundler`)

## Local setup

```sh
git clone <repo-url> aiva
cd aiva
bundle install
cp .env.example .env       # fill in real values
bin/rails db:create db:migrate
bin/rails server
```

The API boots on `http://localhost:3000`.

## Frontend setup

```sh
cd aiva-frontend
yarn install
yarn dev
```

The Vite dev server boots on `http://localhost:5173` and proxies `/api/v1` to the Rails backend.

## Environment variables

| Variable | Purpose |
|---|---|
| `RAILS_ENV` | Rails environment (`development`, `test`, `production`) |
| `DATABASE_URL` | PostgreSQL connection string |
| `SECRET_KEY_BASE` | Rails secret key base (production) |
| `GROQ_API_KEY` | Groq API key for chat and extraction calls |
| `GROQ_CHAT_MODEL` | Groq model id for chat mode (e.g. `llama-3.3-70b-versatile`) |
| `GROQ_EXTRACTION_MODEL` | Groq model id for extraction (e.g. `llama-3.3-70b-versatile`) |
| `AIVA_ADMIN_SCOPE_NAMES` | Comma-separated OAuth scopes that grant AIVA admin access |
| `CORS_ORIGINS` | Comma-separated list of allowed origins for the SPA |
| `UPLOAD_STORAGE_PATH` | Absolute path where uploaded files are stored (outside `public/`) |
| `MAX_UPLOAD_SIZE_MB` | Upload size limit, in megabytes |
| `JWT_SECRET` | Secret used to sign AIVA JWTs (HS256) |
| `LMS_INTROSPECT_PATH` | Path appended to a tenant's host for OAuth introspection |

## Running tests

```sh
bundle exec rspec
```

## Production deployment

Both the web process and the SolidQueue worker are defined in the `Procfile`. Boot them with:

```sh
foreman start
```

See [`docs/deployment.md`](docs/deployment.md) for Nginx SSE configuration, worker setup, and the full production environment checklist.
