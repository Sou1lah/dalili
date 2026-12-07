# Dalili.dz database

Database design for Dalili.dz, a mobile AI assistant that answers university administrative questions for students of Badji Mokhtar University (Annaba, including the Sidi Amar campus) and for Algeria in general. Answers come from official PDF and DOC documents through retrieval-augmented generation (RAG).

> Status: design specification. The migration files in `/supabase/migrations` implement this document. If the two differ, the migrations are the source of truth and this README must be updated.

## Contents

1. [Stack](#stack)
2. [Architecture in one minute](#architecture-in-one-minute)
3. [Entity relationship diagram](#entity-relationship-diagram)
4. [Table dictionary](#table-dictionary)
5. [Indexes](#indexes)
6. [Functions](#functions)
7. [Security model](#security-model)
8. [Data flows](#data-flows)
9. [Setup and local development](#setup-and-local-development)
10. [Conventions](#conventions)
11. [Testing and evaluation](#testing-and-evaluation)
12. [Decisions and trade-offs](#decisions-and-trade-offs)
13. [Glossary](#glossary)
14. [Resources](#resources)

## Stack

| Item | Choice |
|---|---|
| Database | PostgreSQL 15+ on Supabase |
| Extensions | `vector` (pgvector), `pg_trgm`, `unaccent`, `pgcrypto` |
| Authentication | Supabase Auth |
| File storage | Supabase Storage (private bucket `documents`) |
| Embeddings | OpenAI `text-embedding-3-small`, 1536 dimensions |
| Content languages | Arabic (`ar`), Algerian Arabic (`ar-DZ`), French (`fr`), English (`en`) |
| Mobile client | Flutter (anon key and user JWT only) |
| Migrations | Plain numbered SQL files, idempotent |

The embedding dimension is defined in one place. Changing the model means changing that value, creating a new migration and re-embedding all chunks.

## Architecture in one minute

- Documents are collected by a crawler, stored as files in Storage, and described in `documents`.
- Each document is split into `chunks` with an embedding vector and a full-text index.
- A student asks a question in the app. The backend embeds it and calls `search_chunks`, which combines vector and keyword search and returns cited passages.
- The LLM answers only from those passages. Messages, citations and feedback are saved per user.
- Questions that could not be answered are logged (with personal data removed) so the team knows which documents to add.

## Entity relationship diagram

```mermaid
erDiagram
  FACULTIES ||--o{ DEPARTMENTS : has
  FACULTIES ||--o{ OFFICES : hosts
  FACULTIES |o--o{ DOCUMENTS : scopes
  FACULTIES |o--o{ DEADLINES : scopes
  FACULTIES |o--o{ PROFILES : enrolls
  FACULTIES |o--o{ UNANSWERED_QUESTIONS : context
  DEPARTMENTS |o--o{ PROFILES : enrolls
  SOURCES ||--o{ DOCUMENTS : publishes
  DOCUMENTS ||--o{ CHUNKS : split_into
  DOCUMENTS |o--o{ DOCUMENTS : supersedes
  DOCUMENTS |o--o{ DEADLINES : source_of
  PROFILES ||--o{ CONVERSATIONS : owns
  PROFILES ||--o{ DEVICE_TOKENS : registers
  CONVERSATIONS ||--o{ MESSAGES : contains
  MESSAGES ||--o{ FEEDBACK : rated_by
  MESSAGES }o..o{ CHUNKS : cites

  DOCUMENTS {
    uuid id PK
    uuid source_id FK
    uuid faculty_id FK
    text title
    text language
    text doc_type
    text source_url
    text file_hash
    text status
  }
  CHUNKS {
    uuid id PK
    uuid document_id FK
    int chunk_index
    text content
    text article_ref
    vector embedding
    tsvector content_tsv
  }
  PROFILES {
    uuid id PK
    uuid faculty_id FK
    uuid department_id FK
    text level
    text language_pref
  }
  MESSAGES {
    uuid id PK
    uuid conversation_id FK
    text role
    text content
    uuid_array cited_chunk_ids
  }
  INGESTION_RUNS {
    uuid id PK
    int files_seen
    int files_new
    int files_failed
  }
  TEST_QUESTIONS {
    text id PK
    text question
    text category
    text expected_behavior
  }
```

Notes on the diagram:
- `PROFILES.id` equals the Supabase Auth user id. It is shown as the owner of conversations for readability.
- `MESSAGES.cited_chunk_ids` is a UUID array, not a foreign key. The dotted line marks a soft reference.
- `INGESTION_RUNS` and `TEST_QUESTIONS` are standalone operational tables.

## Table dictionary

All tables use `uuid` primary keys (except `test_questions`), `created_at` and `updated_at` (`timestamptz`), and snake_case names. Columns are `NOT NULL` unless marked nullable.

### Reference data

| Table | Purpose | Key columns |
|---|---|---|
| `faculties` | Faculties of the university | `code`, `name_ar`, `name_fr`, `name_en`, `campus` (for example Sidi Amar) |
| `departments` | Departments inside a faculty | `faculty_id`, `name_ar`, `name_fr`, `name_en` |
| `offices` | Administrative offices, used for "please contact" fallbacks | `faculty_id` (nullable), `kind` (`scolarite`, `vice_deanery`, `rectorate`, `library`, `health`, `housing`, `other`), `campus`, `location_note`, `email` and `phone` (nullable) |
| `sources` | Where documents come from | `host`, `base_url`, `kind` (`university`, `ministry`, `journal_officiel`, `onou`, `other`), `trust_level`, `active` |

### Knowledge base

| Table | Purpose | Key columns |
|---|---|---|
| `documents` | One row per source file | `source_id`, `faculty_id` (null means national), `title`, `issuer`, `language`, `doc_type` (`regulation`, `calendar`, `form`, `guide`, `decree`, `arrete`, `circular`, `notice`, `other`), `source_url` (unique), `found_on_url`, `file_hash` (unique), `storage_path`, `published_date`, `valid_from`, `valid_to`, `status` (`active`, `superseded`, `archived`), `superseded_by`, `page_count`, `ocr_used`, `ingested_at` |
| `chunks` | Searchable passages | `document_id`, `chunk_index`, `content`, `article_ref`, `section_ref`, `page_start`, `page_end`, `language`, `token_count`, `embedding` (`vector(1536)`), `embedding_model`, `content_tsv` (generated) |
| `deadlines` | Dates students care about | `faculty_id`, `level`, `title_ar`, `title_fr`, `title_en`, `starts_at`, `ends_at`, `source_document_id`, `status` |

### Users and conversations

| Table | Purpose | Key columns |
|---|---|---|
| `profiles` | One row per student, linked to Supabase Auth | `id` (= auth user id), `faculty_id`, `department_id`, `level` (`L1`, `L2`, `L3`, `M1`, `M2`, `PhD`), `language_pref` |
| `conversations` | A chat thread | `user_id`, `title`, `language` |
| `messages` | Chat turns | `conversation_id`, `role` (`user`, `assistant`, `system`), `content`, `cited_chunk_ids` (uuid[]), `model`, `latency_ms` |
| `feedback` | Thumbs up or down on an answer | `message_id`, `rating` (-1 or 1), `comment` |
| `device_tokens` | Push notification tokens | `user_id`, `token` (unique), `platform` (`android`, `ios`) |

Privacy by design: no national ID, phone number, grades or exam results are stored anywhere in this schema.

### Operations and quality

| Table | Purpose | Key columns |
|---|---|---|
| `unanswered_questions` | Questions the bot could not answer, with personal data removed | `question` (max 2000 characters), `language`, `category`, `reason`, `faculty_id`, `best_score` |
| `ingestion_runs` | Log of each crawl and ingestion run | `started_at`, `finished_at`, `files_seen`, `files_new`, `files_failed`, `notes` |
| `test_questions` | Evaluation set for regression tests | `id` (text, for example `registration.re_registration`), `question`, `phrasing` (text[]), `language` (text[]), `category`, `expected_source_types`, `expected_offices`, `sensitive`, `expected_behavior` (`answer`, `clarify`, `refuse`, `no_document`, `out_of_scope`) |

Shared category values (enforced with a CHECK constraint): `registration`, `exams`, `documents`, `internship`, `campus`, `housing`, `scholarship`, `services`, `elearning`, `progres`, `clubs`, `associations`, `support`, `mobility`, `national`, `after`, `safety`.

## Indexes

| Index | On | Why |
|---|---|---|
| HNSW (`vector_cosine_ops`) | `chunks.embedding` | Fast semantic search |
| GIN | `chunks.content_tsv` | Keyword search that handles French and Arabic through `unaccent` |
| GIN (`pg_trgm`) | `documents.title` | Fuzzy title lookup |
| B-tree | every foreign key | Joins and cascades |
| B-tree | `faculty_id`, `language`, `status`, `doc_type`, `published_date`, `category` | Common filters |
| Partial B-tree | `documents WHERE status = 'active'` | Search only looks at active documents |

## Functions

| Function | Purpose |
|---|---|
| `search_chunks(query_embedding, query_text, p_faculty, p_language, match_count)` | Hybrid search using reciprocal rank fusion. Returns citation fields and an `is_outdated` flag (default threshold: 3 years). Includes national documents (`faculty_id IS NULL`). |
| `find_office(p_faculty, p_kind)` | Best office for the "I could not find this" fallback |
| `log_unanswered(question, language, category, reason, faculty, best_score)` | Trims to 2000 characters, removes emails, phone numbers and long digit sequences, then inserts |
| `mark_document_superseded(old, new)` | Retires an old document and links to its replacement |
| `purge_old_conversations(days)` | Retention job, default 180 days |
| `load_test_questions(jsonb)` | Upserts the evaluation set from `/db/corpus/questions.json` |

## Security model

Row Level Security is enabled on every table and policies use `auth.uid()`.

| Tables | Authenticated student | Service role (backend only) |
|---|---|---|
| `faculties`, `departments`, `offices`, `documents`, `chunks`, `deadlines`, `sources` | Read | Read and write |
| `profiles`, `conversations`, `messages`, `feedback`, `device_tokens` | Own rows only (messages and feedback are checked through the parent conversation) | Full |
| `unanswered_questions`, `test_questions`, `ingestion_runs` | No access | Full |

Additional rules:
- The mobile app never sees `chunks.embedding` or `documents.storage_path`.
- The storage bucket `documents` is private. The backend issues signed URLs.
- The service-role key lives only on the server and in secret managers. It must never be committed or shipped in the Flutter app.
- No secrets or real personal data in migrations or seed files.

## Data flows

Ingestion (offline, scheduled):
1. The crawler downloads files and writes a manifest (URL, hash, date).
2. New files go to Storage, and a row is added to `documents`. A changed hash means a new version, and `mark_document_superseded` retires the old one.
3. Text is extracted (OCR for scans), split by article or section, embedded and inserted into `chunks`.
4. The run is recorded in `ingestion_runs`.

Question answering (online):
1. The app sends the question with the user's JWT.
2. The backend embeds the question and calls `search_chunks` with the student's faculty and language.
3. If no passage passes the score threshold, the backend calls `log_unanswered` and `find_office`, then replies "I could not find this" with the office to contact.
4. Otherwise the LLM answers from the passages, and `messages.cited_chunk_ids` stores the citations.

Citation format used by the app: `{title} - {issuer}, {date}, {source URL}, page or section {reference}`.

## Setup and local development

Prerequisites: Supabase CLI, Docker, and an OpenAI API key (backend only).

```bash
supabase init                 # once
supabase start                # local Postgres, Auth and Storage
supabase db reset             # applies /supabase/migrations and /supabase/seed.sql
supabase test db              # runs /supabase/tests
```

For a hosted project:

```bash
supabase link --project-ref <your-project-ref>
supabase db push
```

Environment variables (backend and ingestion only):

| Variable | Used for |
|---|---|
| `SUPABASE_URL` | Project URL |
| `SUPABASE_ANON_KEY` | Client access (safe for the app) |
| `SUPABASE_SERVICE_ROLE_KEY` | Admin and ingestion (server only, never in the app) |
| `OPENAI_API_KEY` | Embeddings and answers (server only) |

## Conventions

- Table and column names: snake_case, plural table names.
- Every enum-like column uses a CHECK constraint, never free text.
- Foreign keys declare `ON DELETE` behavior explicitly.
- `updated_at` is maintained by a trigger.
- No `SELECT *` in functions or views.
- No binary files or PDFs in tables.
- Migrations are numbered (`0001_init.sql`), idempotent and reviewed in pull requests.
- Each chunk stores the embedding model name so a model change can be done gradually.

## Testing and evaluation

Database tests (in `/supabase/tests`) must prove:
- Migrations run twice on a fresh project without errors.
- Search returns relevant rows for an Arabic, a French and an English query.
- A user cannot read another user's conversations or messages.
- The client role cannot select `embedding` or `storage_path`.
- `log_unanswered` removes an email and a 10-digit number.
- `EXPLAIN ANALYZE` shows index use for vector search and faculty filtering.

Answer-quality evaluation uses `test_questions`: about 50 questions in Arabic, French and English, each with expected source types and an expected behavior (`answer`, `clarify`, `refuse`, `no_document`, `out_of_scope`). Run it after every change to chunking, embeddings or prompts.

## Decisions and trade-offs

| Decision | Reason | Trade-off |
|---|---|---|
| One Postgres for relational data and vectors | Fewer moving parts for a small team | Very large corpora may later need a dedicated vector store |
| Hybrid search (vector plus full-text) | Article numbers and exact terms are common in regulations | Slightly more complex ranking function |
| OpenAI `text-embedding-3-small` | Multilingual, simple to operate | Data leaves the country and has a per-use cost. A self-hosted model such as `bge-m3` is the planned alternative |
| Documents versioned by status and `superseded_by` | Regulations change and old rules must not be cited as current | Needs a reliable ingestion process |
| No grades or ID data | Removes the most sensitive data class | The bot cannot answer personal academic questions and redirects to PROGRES |
| Files in Storage, metadata in tables | Keeps the database small and backups fast | Two systems to keep consistent |

## Glossary

| Term | Meaning |
|---|---|
| RAG | Retrieval-augmented generation: search first, then answer from the retrieved text |
| Chunk | A short passage of a document, the unit that is embedded and searched |
| Embedding | A vector of numbers representing the meaning of a text |
| pgvector | PostgreSQL extension for vector storage and similarity search |
| HNSW | Index type for fast approximate nearest-neighbor search |
| RLS | Row Level Security: per-row access rules enforced by the database |
| RRF | Reciprocal rank fusion: a method to merge two ranked result lists |
| LMD | Licence-Master-Doctorat, the Algerian degree system |
| PROGRES | National student portal of the Ministry of Higher Education |
| MESRS | Ministry of Higher Education and Scientific Research |
| Scolarite | University registrar office |

## Resources

- Supabase Row Level Security: https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase pgvector: https://supabase.com/docs/guides/database/extensions/pgvector
- Supabase hybrid search: https://supabase.com/docs/guides/ai/hybrid-search
- Supabase Storage access control: https://supabase.com/docs/guides/storage/security/access-control
- Supabase CLI: https://supabase.com/docs/guides/local-development/cli/getting-started
- pgvector project: https://github.com/pgvector/pgvector
- PostgreSQL full-text search: https://www.postgresql.org/docs/current/textsearch.html
- OpenAI embeddings: https://platform.openai.com/docs/guides/embeddings
- Mermaid ER diagram syntax: https://mermaid.js.org/syntax/entityRelationshipDiagram.html
- MESRS: https://www.mesrs.dz
- PROGRES: https://progres.mesrs.dz
