-- Separate documents with a verified official origin from ones still awaiting
-- provenance review. Both are searchable; trusted ones rank first and the API
-- labels untrusted sources so answers can warn the student.
alter table public.documents
  add column if not exists trust_level text not null default 'untrusted'
  check (trust_level in ('trusted', 'untrusted'));

drop function if exists public.search_chunks(vector, text, text, integer);

create function public.search_chunks(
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
  trust_level text,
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
      c.id, c.document_id, c.content, c.section_ref, c.article_ref,
      c.page_start, c.page_end, c.language, c.embedding, c.content_tsv,
      d.title, d.issuer, d.source_url, d.publication_date, d.trust_level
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
    e.id, e.document_id, e.title, e.issuer, e.source_url, e.publication_date,
    e.section_ref, e.article_ref, e.page_start, e.page_end, e.language,
    e.content, e.trust_level,
    -- Trusted passages get a bonus worth roughly ten rank positions.
    f.score + case when e.trust_level = 'trusted' then 0.003 else 0 end as score,
    1 - (e.embedding <=> p_query_embedding) as vector_similarity,
    f.lexical_rank
  from fused f
  join eligible e on e.id = f.id
  order by 14 desc
  limit greatest(1, least(p_match_count, 20));
$$;

revoke all on function public.search_chunks(vector, text, text, integer) from public;
grant execute on function public.search_chunks(vector, text, text, integer) to service_role;
