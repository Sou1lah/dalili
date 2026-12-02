create extension if not exists vector;

create or replace function public.normalize_search_text(p_text text)
returns text
language sql
immutable
parallel safe
set search_path = pg_catalog
as $$
  select regexp_replace(
    translate(lower(coalesce(p_text, '')), 'أإآٱىةؤئك', 'اااايهويك'),
    '[ًٌٍَُِّْٰـ]',
    '',
    'g'
  );
$$;

create table if not exists public.sources (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  host text not null unique,
  base_url text not null check (base_url like 'https://%'),
  source_type text not null check (
    source_type in ('university', 'ministry', 'national_journal', 'other_official')
  ),
  is_approved boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.documents (
  id uuid primary key default gen_random_uuid(),
  source_id uuid not null references public.sources(id),
  source_url text not null,
  title text not null,
  issuer text not null,
  institution_code text,
  language text not null check (language in ('ar', 'ar-DZ', 'fr', 'en', 'mixed', 'unknown')),
  document_type text not null check (
    document_type in (
      'regulation', 'calendar', 'form', 'guide', 'decree',
      'arrete', 'circular', 'notice', 'course_material', 'other'
    )
  ),
  file_hash text not null unique check (file_hash ~ '^[0-9a-f]{64}$'),
  storage_path text not null,
  publication_date date,
  valid_from date,
  valid_to date,
  document_status text not null default 'active' check (
    document_status in ('active', 'superseded', 'archived')
  ),
  review_status text not null default 'pending' check (
    review_status in ('pending', 'approved', 'rejected')
  ),
  superseded_by uuid references public.documents(id),
  page_count integer check (page_count is null or page_count > 0),
  ocr_used boolean not null default false,
  extraction_model text,
  created_at timestamptz not null default now(),
  check (valid_to is null or valid_from is null or valid_to >= valid_from)
);

create table if not exists public.chunks (
  id uuid primary key default gen_random_uuid(),
  document_id uuid not null references public.documents(id) on delete cascade,
  chunk_index integer not null check (chunk_index >= 0),
  content text not null check (length(trim(content)) > 0),
  section_ref text,
  article_ref text,
  page_start integer check (page_start is null or page_start > 0),
  page_end integer check (page_end is null or page_end >= page_start),
  language text not null check (language in ('ar', 'ar-DZ', 'fr', 'en', 'mixed', 'unknown')),
  token_count integer not null check (token_count > 0),
  embedding vector(1536) not null,
  embedding_model text not null,
  content_tsv tsvector generated always as (
    to_tsvector(
      'simple'::regconfig,
      public.normalize_search_text(coalesce(content, ''))
    )
  ) stored,
  created_at timestamptz not null default now(),
  unique (document_id, chunk_index)
);

create table if not exists public.ingestion_runs (
  id uuid primary key default gen_random_uuid(),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  files_seen integer not null default 0,
  files_approved integer not null default 0,
  files_indexed integer not null default 0,
  files_failed integer not null default 0,
  notes text
);

create table if not exists public.ingestion_file_results (
  id bigint generated always as identity primary key,
  run_id uuid not null references public.ingestion_runs(id) on delete cascade,
  file_hash text not null check (file_hash ~ '^[0-9a-f]{64}$'),
  outcome text not null check (outcome in ('indexed', 'skipped', 'failed')),
  error_code text,
  created_at timestamptz not null default now(),
  unique (run_id, file_hash),
  check ((outcome = 'failed') = (error_code is not null))
);

create table if not exists public.api_quota_windows (
  actor_id text not null,
  window_kind text not null check (window_kind in ('minute', 'day')),
  window_start timestamptz not null,
  request_count integer not null check (request_count > 0),
  primary key (actor_id, window_kind, window_start)
);

create index if not exists documents_active_scope_idx
  on public.documents (institution_code, language, publication_date desc)
  where document_status = 'active' and review_status = 'approved';
create index if not exists documents_source_url_active_idx
  on public.documents (source_id, source_url)
  where document_status = 'active';
create index if not exists chunks_content_tsv_idx
  on public.chunks using gin (content_tsv);
create index if not exists chunks_embedding_hnsw_idx
  on public.chunks using hnsw (embedding vector_cosine_ops);
create index if not exists chunks_document_pages_idx
  on public.chunks (document_id, page_start, page_end);

alter table public.sources enable row level security;
alter table public.documents enable row level security;
alter table public.chunks enable row level security;
alter table public.ingestion_runs enable row level security;
alter table public.ingestion_file_results enable row level security;
alter table public.api_quota_windows enable row level security;

insert into storage.buckets (id, name, public)
values ('university-documents', 'university-documents', false)
on conflict (id) do update set public = false;

create or replace function public.search_chunks(
  p_query_embedding vector(1536),
  p_query_text text,
  p_institution text default 'UBMA',
  p_match_count integer default 8
)
returns table (
  chunk_id uuid,
  document_id uuid,
  title text,
  issuer text,
  source_url text,
  publication_date date,
  section_ref text,
  article_ref text,
  page_start integer,
  page_end integer,
  language text,
  content text,
  score double precision,
  vector_similarity double precision,
  lexical_rank integer
)
language sql
stable
security invoker
set search_path = public, extensions
as $$
  with eligible as (
    select
      c.id,
      c.document_id,
      c.content,
      c.section_ref,
      c.article_ref,
      c.page_start,
      c.page_end,
      c.language,
      c.embedding,
      c.content_tsv,
      d.title,
      d.issuer,
      d.source_url,
      d.publication_date
    from public.chunks c
    join public.documents d on d.id = c.document_id
    join public.sources s on s.id = d.source_id
    where d.document_status = 'active'
      and d.review_status = 'approved'
      and s.is_approved
      and (d.institution_code is null or d.institution_code = p_institution)
      and (d.valid_from is null or d.valid_from <= current_date)
      and (d.valid_to is null or d.valid_to >= current_date)
  ),
  query_terms as (
    select websearch_to_tsquery(
      'simple'::regconfig,
      public.normalize_search_text(coalesce(p_query_text, ''))
    ) as value
  ),
  vector_ranked as (
    select e.id, row_number() over (order by e.embedding <=> p_query_embedding)::integer as rank
    from eligible e
    order by e.embedding <=> p_query_embedding
    limit greatest(1, least(p_match_count * 4, 80))
  ),
  text_ranked as (
    select e.id, row_number() over (
      order by ts_rank_cd(e.content_tsv, q.value) desc
    )::integer as rank
    from eligible e
    cross join query_terms q
    where numnode(q.value) > 0 and e.content_tsv @@ q.value
    order by ts_rank_cd(e.content_tsv, q.value) desc
    limit greatest(1, least(p_match_count * 4, 80))
  ),
  fused as (
    select
      id,
      sum(1.0 / (60 + rank)) as score,
      (min(rank) filter (where match_source = 'text'))::integer as lexical_rank
    from (
      select id, rank, 'vector'::text as match_source from vector_ranked
      union all
      select id, rank, 'text'::text as match_source from text_ranked
    ) matches
    group by id
  )
  select
    e.id,
    e.document_id,
    e.title,
    e.issuer,
    e.source_url,
    e.publication_date,
    e.section_ref,
    e.article_ref,
    e.page_start,
    e.page_end,
    e.language,
    e.content,
    f.score,
    1 - (e.embedding <=> p_query_embedding) as vector_similarity,
    f.lexical_rank
  from fused f
  join eligible e on e.id = f.id
  order by f.score desc
  limit greatest(1, least(p_match_count, 20));
$$;

create or replace function public.consume_api_quota(
  p_actor_id text,
  p_minute_limit integer default 8,
  p_daily_limit integer default 80
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  minute_bucket timestamptz := date_trunc('minute', now());
  day_bucket timestamptz := date_trunc('day', now());
  minute_count integer;
  day_count integer;
begin
  if p_minute_limit < 1 or p_daily_limit < 1 or nullif(trim(p_actor_id), '') is null then
    return false;
  end if;

  insert into public.api_quota_windows (actor_id, window_kind, window_start, request_count)
  values (p_actor_id, 'day', day_bucket, 1)
  on conflict (actor_id, window_kind, window_start)
  do update set request_count = public.api_quota_windows.request_count + 1
  where public.api_quota_windows.request_count < p_daily_limit
  returning request_count into day_count;

  if day_count is null then
    return false;
  end if;

  insert into public.api_quota_windows (actor_id, window_kind, window_start, request_count)
  values (p_actor_id, 'minute', minute_bucket, 1)
  on conflict (actor_id, window_kind, window_start)
  do update set request_count = public.api_quota_windows.request_count + 1
  where public.api_quota_windows.request_count < p_minute_limit
  returning request_count into minute_count;

  if minute_count is null then
    delete from public.api_quota_windows
    where actor_id = p_actor_id
      and window_kind = 'day'
      and window_start = day_bucket
      and request_count = 1;
    update public.api_quota_windows
    set request_count = request_count - 1
    where actor_id = p_actor_id
      and window_kind = 'day'
      and window_start = day_bucket
      and request_count > 1;
    return false;
  end if;

  return true;
end;
$$;

revoke all on public.sources, public.documents, public.chunks,
  public.ingestion_runs, public.ingestion_file_results, public.api_quota_windows
  from anon, authenticated;
revoke all on function public.search_chunks(vector, text, text, integer) from public;
revoke all on function public.consume_api_quota(text, integer, integer) from public;
grant execute on function public.search_chunks(vector, text, text, integer) to service_role;
grant execute on function public.consume_api_quota(text, integer, integer) to service_role;
