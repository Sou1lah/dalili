# Dalili RAG backend

The backend retrieves approved university-document passages from Postgres/pgvector
and streams grounded answers from Google AI. Google credentials and database
service credentials belong only in the backend environment, never in the app.
Each question and only the retrieved excerpts are sent to Google AI; the full
corpus is not sent.

## Quick local setup (no Supabase)

Runs the whole RAG pipeline on your machine: Postgres + pgvector in Docker,
Gemini for embeddings and answers, PDFs read from disk.

```sh
# 1. Database (data persists in the dalili-pgdata volume)
docker run -d --name dalili-pg -e POSTGRES_USER=dalili -e POSTGRES_PASSWORD=dalili \
  -e POSTGRES_DB=dalili -p 127.0.0.1:54329:5432 -v dalili-pgdata:/var/lib/postgresql/data \
  pgvector/pgvector:pg17
export PGPASSWORD=dalili
for f in ../supabase/local/supabase_shim.sql ../supabase/migrations/*.sql; do
  psql -h 127.0.0.1 -p 54329 -U dalili -d dalili -v ON_ERROR_STOP=1 -f "$f"
done

# 2. backend/.env
#   APP_ENV=development
#   ALLOW_UNAUTHENTICATED_LOCAL=true
#   GEMINI_API_KEY=...
#   DATABASE_URL=postgresql://dalili:dalili@127.0.0.1:54329/dalili

# 3. OCR for scanned and badly extracted pages (Fedora)
sudo dnf install tesseract-langpack-ara tesseract-langpack-fra

# 4. Index: approved rows are trusted, pending rows are indexed as untrusted
uv run python -m app.ingestion --include-unverified \
  --manifest ../knowledge_base/corpus_audit.csv \
  --root ../knowledge_base/.downloads --registry ../scripts/source_registry.json

# 5. Serve
uv run uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Re-running ingestion skips files already indexed, so it can be stopped and
resumed. Embedding calls are paced for the Gemini free tier (about 25k tokens per
minute), so a full corpus takes hours there; a paid tier is much faster.

### Share the app through a temporary HTTPS tunnel

Release builds only call HTTPS. To let a shared APK reach this laptop:

```sh
# backend/.env: TRUST_PROXY_HEADERS=true  (quotas per phone, not per tunnel)
uv run uvicorn app.main:app --host 127.0.0.1 --port 8000
ngrok http 127.0.0.1:8000
DALILI_API_URL=https://<your-ngrok-domain> npm run apk   # from the repo root
```

Ask works only while the API, the tunnel and the database run on this machine.
Development mode has no sign-in: anyone with the APK can ask questions, within
the per-device quota, using your Gemini key.

### Trust levels

- **trusted**: `review_status=approved` with a verified official URL. Ranked first.
- **untrusted**: still `pending`; indexed with a `local:` URL and the file's first
  text line as title. The API returns `"trusted": false` and the answer carries
  a warning. Fill in `source_url`, `title` and set `approved` in the audit CSV to
  promote a file.

### Answer templates (`app/templates.py`)

- **Found**: the model fills a fixed layout (short answer, numbered steps,
  documents to bring) and cites `[S1]`. The server appends the "check with the
  administration" note and, if any source is untrusted, the unverified warning.
- **Not found**: when retrieval is below `MIN_RETRIEVAL_SIMILARITY` or the model
  answers `NOT_FOUND`, the server sends a fixed localized refusal with next steps.
  No model text reaches the student in that case.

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
