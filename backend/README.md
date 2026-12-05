# Dalili.dz backend

FastAPI + ChromaDB retrieval over `knowledge_base/pages/*.pages.md`. Embeddings and answers both
come from one OpenAI-compatible provider (Google Gemini by default), so the server needs no local
model and runs in under 100 MB of RAM.

| File | What it does |
| --- | --- |
| `main.py` | `GET /health`, `POST /v1/ask` (event stream used by the app), `POST /v1/transcribe` (WAV to text), older `POST /ask` |
| `router.py` | Greetings, thanks and "who are you" replies in French, Arabic and English, without an LLM call |
| `rag.py` | Scope check and French query rewrite, hybrid search (vectors + BM25), streamed answer with `[S1]` citations |
| `ocr.py` | Re-extracts scanned PDFs with Gemini into `knowledge_base/pages` (review before indexing) |
| `ingest.py` | Indexes page-indexed Markdown into `db/`. Skips files marked `manual_ocr_required` |
| `test_ingest.py`, `test_main.py` | Self-checks without network calls: `python test_ingest.py && python test_main.py` |
| `db/` | The prebuilt index, committed so the server starts without re-embedding |

## Run locally

From the repository root, with Python 3.12:

```sh
cd backend
uv venv -p 3.12 .venv
uv pip install -p .venv -r requirements.txt
cp .env.example .env        # then paste your Gemini key
.venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000 --env-file .env
```

Test it:

```sh
curl -s localhost:8000/ask -H 'Content-Type: application/json' \
  -d '{"question":"Comment accéder à la plateforme e-learning ?","lang":"fr"}'
```

## Updating the index

Whenever `knowledge_base/pages` changes, rebuild and commit `backend/db`:

```sh
cd backend
set -a; . ./.env; set +a
.venv/bin/python ingest.py
```

Gemini's free tier allows 1,000 embedding requests per day and each chunk counts as one, so the
current corpus (183 chunks) can be indexed a few times a day. A failed run keeps the old index.
Changing `EMBED_MODEL` or `EMBED_DIM` means re-indexing.

## Deploy to Render (free)

1. Push this branch to GitHub.
2. On <https://dashboard.render.com>, choose **New → Blueprint**, connect the `dalili` repository
   and pick the branch. Render reads `render.yaml` at the repository root.
3. When asked, paste your Gemini key as `LLM_API_KEY`.
4. When the deploy is live, check `https://dalili-api.onrender.com/health` (Render shows the
   exact URL).
5. Build the app against it:

   ```sh
   API_URL=https://dalili-api.onrender.com npm run apk
   ```

A free Render service sleeps after 15 minutes without traffic and takes about a minute to wake.
Open `/health` a few minutes before a demo.

## Backup for demo day: tunnel from a laptop

Run the server locally (above), then expose it over HTTPS:

```sh
cloudflared tunnel --url http://localhost:8000
```

Build or run the app with the printed `https://….trycloudflare.com` URL as `API_URL`. The URL
changes each time the tunnel restarts.

If the backend cannot be reached, the app falls back to its built-in demo answers.

## How a question is handled

1. Greetings, thanks and "who are you" get a fixed reply (`intent: greeting`), with no LLM call.
2. One Gemini call checks the scope and rewrites the question as a French search query (the
   documents are mostly French). Off-topic messages get a polite refusal (`intent: off_topic`).
3. Hybrid search: vector search on the French query and the original question, plus BM25 keyword
   search, merged by reciprocal rank fusion. A chunk is kept only with a close vector match or a
   top keyword match.
4. Gemini answers from the numbered sources only, streamed line by line, each step tagged `[S1]`.
   With no usable sources it says so (`intent: not_found`).

Every `/v1/ask` and `/v1/transcribe` call is limited to `RATE_LIMIT_PER_MINUTE` (default 20) per client.

## Before a public launch

Restrict CORS and tune `MAX_DISTANCE` on the 30-question test sheet.
