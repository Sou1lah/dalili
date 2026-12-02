# Dalili RAG backend

The backend retrieves approved university-document passages from Postgres/pgvector
and streams grounded answers from Google AI. Google credentials and database
service credentials belong only in the backend environment, never in the app.
Each question and only the retrieved excerpts are sent to Google AI; the full
corpus is not sent.

## Local API

```sh
cd backend
uv sync --group dev
cp .env.example .env
# Set local Supabase credentials and GEMINI_API_KEY in backend/.env.
uv run uvicorn app.main:app --host 127.0.0.1 --port 8000
```

In development only, `ALLOW_UNAUTHENTICATED_LOCAL=true` permits the Android
emulator to use the local API. Build or run Flutter with
`--dart-define=DALILI_API_URL=http://10.0.2.2:8000`. Production must use HTTPS,
set `APP_ENV=production`, disable local unauthenticated access, and configure
Supabase Auth. The Flutter app does not yet include a sign-in flow, so production
question requests require that client-side auth work before release.

## Deploy on Railway

`railway.json` tells Railway how to build (Railpack + `uv.lock`) and start the API,
and uses `/health` as the health check. The database stays on Supabase; Railway
only runs this FastAPI service.

```sh
cd backend
railway login
railway init            # or: railway link, for an existing project
railway up              # uploads this folder and deploys it
railway domain          # creates the public https://<name>.up.railway.app URL
```

Set the service variables in the Railway dashboard (Variables tab), copying the
names from `.env.example`. At minimum: `GEMINI_API_KEY`, `DATABASE_URL`,
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `APP_ENV`. Never commit them.

- `DATABASE_URL`: use Supabase's **session pooler** connection string
  (Project Settings > Database > Connect). The direct `db.<ref>.supabase.co`
  host is IPv6-only on the free plan and may not be reachable from Railway.
  Keep using the direct connection for running migrations from your machine.
- Auth: `APP_ENV=production` requires a Supabase sign-in token on every
  question, and the app has no sign-in screen yet, so every question would get
  401. For a demo you can set `APP_ENV=development` and
  `ALLOW_UNAUTHENTICATED_LOCAL=true`; the API is then public and every caller
  shares one quota (`MAX_REQUESTS_PER_MINUTE` / `MAX_REQUESTS_PER_DAY`), which
  caps Gemini usage. Switch back to production once sign-in ships.

Check the deploy with `curl https://<name>.up.railway.app/health`; it should
return `{"ready": true, "missing": []}`. Then build the app against it:

```sh
cd mobile
flutter build apk --release --dart-define=DALILI_API_URL=https://<name>.up.railway.app
```

## Database setup

Apply `supabase/migrations/0001_rag.sql` to a Supabase project with a **direct,
non-pooled** Postgres connection. For example, from `backend/`:

```sh
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 \
  -f ../supabase/migrations/0001_rag.sql
```

Make `DATABASE_URL` available to the shell from your secret manager or local
environment before running `psql`; the backend's `.env` file is not sourced by
the shell.

The migration creates the private document bucket, RLS-protected tables,
hybrid-search and quota functions. Keep the connection string in an ignored
local environment file or a deployment secret manager.

## Review and index the corpus

The checked-in audit manifest describes local files by SHA-256 and does not
contain extracted document text. Review each source before approving it:

- Confirm the source URL is the official issuing institution and is covered by
  `scripts/source_registry.json`.
- Fill in the title, issuer, institution, language, document type, and any known
  publication or validity dates.
- Set `provenance=verified` and `review_status=approved` only after that review.
- Keep scans or unclear, outdated, superseded, or personal documents unapproved.

Re-running the audit preserves review metadata for unchanged content hashes.
Start with a no-write check:

```sh
python3 scripts/audit_corpus.py
cd backend
uv run python -m app.ingestion --dry-run \
  --manifest ../knowledge_base/corpus_audit.csv \
  --root ../knowledge_base/.downloads \
  --registry ../scripts/source_registry.json
```

Real ingestion requires `DATABASE_URL`, `GEMINI_API_KEY`, `SUPABASE_URL`, and
`SUPABASE_SERVICE_ROLE_KEY` in the backend environment. It stores original files
in private object storage, extracts page-aware text, uses Arabic/French/English
OCR where required, chunks and embeds approved content, and records each file
outcome. Do not run it against the current corpus until its provenance and
authority have been reviewed.

Run backend tests with `uv run pytest -q` from `backend/`. A successful API
health check does not imply that any reviewed documents have been indexed.
