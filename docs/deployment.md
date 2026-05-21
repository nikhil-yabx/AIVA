# Deployment

This guide covers the production-only concerns of running AIVA: front-end proxying with Nginx (with SSE), running the SolidQueue worker alongside Puma, and the environment variable checklist.

## Nginx config for SSE

The chat endpoint streams via Server-Sent Events when the client sends `Accept: text/event-stream`. Nginx must be told not to buffer the response and not to time out long-lived connections.

```nginx
upstream aiva_backend {
  server 127.0.0.1:3000;
}

server {
  listen 443 ssl http2;
  server_name aiva.example.com;

  # SSL config omitted

  location /api/v1/conversations/ {
    proxy_pass http://aiva_backend;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header X-Request-Id $request_id;

    # SSE-critical settings
    proxy_buffering off;
    proxy_cache off;
    proxy_read_timeout 300s;
    proxy_send_timeout 300s;
    chunked_transfer_encoding on;
  }

  location / {
    proxy_pass http://aiva_backend;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
  }
}
```

Key directives:

- `proxy_buffering off` — without this, Nginx accumulates the entire SSE stream before forwarding it to the client.
- `proxy_read_timeout 300s` — Claude Sonnet replies can take well over the default 60 seconds; raise to at least 5 minutes.
- `proxy_cache off` — never cache an SSE stream.

## SolidQueue worker startup

SolidQueue is the background job backend. In production the worker runs as a separate process. The `Procfile` already defines both:

```
web:    bundle exec puma -C config/puma.rb
worker: bundle exec rake solid_queue:start
```

Boot both processes with Foreman (or your process supervisor — systemd, Docker Compose, Kamal, etc.):

```sh
foreman start
```

The worker reads `config/queue.yml` (default + `cleanup` queues) and the recurring schedule in `config/recurring.yml`, where `RetentionCleanupJob` is registered to run daily at 02:00 UTC. Make sure the worker process has the same env vars as the web process — in particular `DATABASE_URL`, `UPLOAD_STORAGE_PATH`, and `ANTHROPIC_API_KEY`.

If you split web and worker onto separate hosts, both must mount the same `UPLOAD_STORAGE_PATH` (or the worker will be unable to delete files during retention cleanup).

## Environment variable checklist

Set every variable below before booting in production. Missing values either crash the boot (good) or silently disable a feature (bad) — verify all of them.

- [ ] `RAILS_ENV=production`
- [ ] `DATABASE_URL` — PostgreSQL connection string
- [ ] `SECRET_KEY_BASE` — generated with `bin/rails secret`
- [ ] `JWT_SECRET` — long random string, never reused across environments
- [ ] `ANTHROPIC_API_KEY` — Anthropic production key
- [ ] `CLAUDE_CHAT_MODEL` — chat model id (e.g. `claude-sonnet-4-6`)
- [ ] `CLAUDE_EXTRACTION_MODEL` — extraction model id (e.g. `claude-opus-4-7`)
- [ ] `AIVA_ADMIN_SCOPE_NAMES` — comma-separated scopes that grant admin
- [ ] `CORS_ORIGINS` — comma-separated SPA origins (no trailing slash)
- [ ] `UPLOAD_STORAGE_PATH` — absolute path, writable by both web and worker, outside `public/`
- [ ] `MAX_UPLOAD_SIZE_MB` — server-enforced upload limit
- [ ] `LMS_INTROSPECT_PATH` — introspection path appended to each tenant's host
- [ ] `WEB_CONCURRENCY` — Puma worker count (Puma config reads this)
- [ ] `RAILS_MAX_THREADS` — Puma threads per worker (tune for SSE: keep headroom for long-lived streams)
- [ ] `AIVA_STUB_LMS_SUBMISSION` — leave **unset** in production (set only in dev/test)

After deploy, verify:

- `GET /health` returns 200
- An admin can list tenants via `/admin/lms_tenants`
- A test chat message returns within the SSE timeout
- `solid_queue:start` shows the recurring `RetentionCleanupJob` in its schedule
