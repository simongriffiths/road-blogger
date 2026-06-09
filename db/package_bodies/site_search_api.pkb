-- INTENT:
-- Purpose: Implement site search import and query APIs.
-- Approach: Manage import runs, page/chunk upserts, stale content cleanup, embeddings metadata, and search responses.
-- Reason: Hugo indexing and public search depend on consistent database-side ingestion and retrieval behaviour.
-- Expected objects:
--   SITE_SEARCH_API package body
--   SITE_SEARCH_IMPORT_RUNS interactions
--   SITE_PAGES interactions
--   SITE_PAGE_CHUNKS interactions
-- Risk: Medium
-- Prior history checked: SITE_SEARCH_API and site search contract runs were reviewed in db-history.
-- END INTENT

create or replace package body site_search_api as
  function clean_varchar(
    p_value in varchar2,
    p_max   in pls_integer
  ) return varchar2 is
  begin
    return substr(trim(p_value), 1, p_max);
  end clean_varchar;

  function required_run_status(
    p_import_run_id in number
  ) return varchar2 is
    l_status site_search_import_runs.status%type;
  begin
    select status
      into l_status
      from site_search_import_runs
     where import_run_id = p_import_run_id;

    return l_status;
  exception
    when no_data_found then
      raise_application_error(-20110, 'Unknown search import run: ' || p_import_run_id);
  end required_run_status;

  procedure assert_running_import(
    p_import_run_id in number
  ) is
  begin
    if required_run_status(p_import_run_id) != 'RUNNING' then
      raise_application_error(-20111, 'Search import run is not RUNNING: ' || p_import_run_id);
    end if;
  end assert_running_import;

  function begin_import(
    p_source_label in varchar2 default null
  ) return number is
    l_import_run_id site_search_import_runs.import_run_id%type;
    l_source_label site_search_import_runs.source_label%type := clean_varchar(p_source_label, 500);
  begin
    insert into site_search_import_runs (
      source_label
    ) values (
      l_source_label
    )
    returning import_run_id into l_import_run_id;

    return l_import_run_id;
  end begin_import;

  procedure complete_import(
    p_import_run_id in number
  ) is
  begin
    assert_running_import(p_import_run_id);

    update site_pages
       set status = 'STALE',
           row_updated_at = systimestamp
     where status = 'PUBLISHED'
       and (
         last_import_run_id is null
         or last_import_run_id != p_import_run_id
       );

    update site_search_import_runs r
       set status = 'COMPLETE',
           completed_at = systimestamp,
           pages_seen = (
             select count(*)
               from site_pages p
              where p.last_import_run_id = r.import_run_id
           ),
           pages_created = (
             select count(*)
               from site_pages p
              where p.last_import_run_id = r.import_run_id
                and p.created_at >= r.started_at
           ),
           pages_updated = (
             select count(*)
               from site_pages p
              where p.last_import_run_id = r.import_run_id
                and p.created_at < r.started_at
           ),
           chunks_seen = (
             select count(*)
               from site_page_chunks c
               join site_pages p on p.page_id = c.page_id
              where p.last_import_run_id = r.import_run_id
           ),
           chunks_created = (
             select count(*)
               from site_page_chunks c
               join site_pages p on p.page_id = c.page_id
              where p.last_import_run_id = r.import_run_id
                and c.created_at >= r.started_at
           ),
           chunks_updated = (
             select count(*)
               from site_page_chunks c
               join site_pages p on p.page_id = c.page_id
              where p.last_import_run_id = r.import_run_id
                and c.created_at < r.started_at
           )
     where r.import_run_id = p_import_run_id;
  end complete_import;

  procedure fail_import(
    p_import_run_id in number,
    p_error_message in varchar2
  ) is
    l_error_message site_search_import_runs.error_message%type := clean_varchar(p_error_message, 4000);
  begin
    update site_search_import_runs
       set status = 'FAILED',
           completed_at = systimestamp,
           error_message = l_error_message
     where import_run_id = p_import_run_id;

    if sql%rowcount = 0 then
      raise_application_error(-20110, 'Unknown search import run: ' || p_import_run_id);
    end if;
  end fail_import;

  function upsert_page(
    p_import_run_id in number,
    p_url_path in varchar2,
    p_title in varchar2,
    p_content_hash in varchar2,
    p_canonical_url in varchar2 default null,
    p_source_path in varchar2 default null,
    p_description in varchar2 default null,
    p_language in varchar2 default null,
    p_published_at in timestamp with time zone default null,
    p_updated_at in timestamp with time zone default null,
    p_tags_json in clob default null,
    p_body_text in clob default null
  ) return number is
    l_page_id site_pages.page_id%type;
    l_url_path site_pages.url_path%type := clean_varchar(p_url_path, 2000);
    l_title site_pages.title%type := clean_varchar(p_title, 500);
    l_content_hash site_pages.content_hash%type := clean_varchar(p_content_hash, 128);
    l_canonical_url site_pages.canonical_url%type := clean_varchar(p_canonical_url, 2000);
    l_source_path site_pages.source_path%type := clean_varchar(p_source_path, 2000);
    l_description site_pages.description%type := clean_varchar(p_description, 1000);
    l_language site_pages.language%type := clean_varchar(p_language, 20);
  begin
    assert_running_import(p_import_run_id);

    if l_url_path is null then
      raise_application_error(-20112, 'Page URL path is required.');
    end if;

    if l_title is null then
      raise_application_error(-20113, 'Page title is required.');
    end if;

    if l_content_hash is null then
      raise_application_error(-20114, 'Page content hash is required.');
    end if;

    begin
      select page_id
        into l_page_id
        from site_pages
       where url_path = l_url_path
       for update;

      update site_pages
         set canonical_url = l_canonical_url,
             source_path = l_source_path,
             title = l_title,
             description = l_description,
             language = l_language,
             published_at = p_published_at,
             updated_at = p_updated_at,
             tags_json = p_tags_json,
             body_text = p_body_text,
             content_hash = l_content_hash,
             status = 'PUBLISHED',
             last_import_run_id = p_import_run_id,
             last_indexed_at = systimestamp,
             row_updated_at = systimestamp
       where page_id = l_page_id;
    exception
      when no_data_found then
        insert into site_pages (
          url_path,
          canonical_url,
          source_path,
          title,
          description,
          language,
          published_at,
          updated_at,
          tags_json,
          body_text,
          content_hash,
          status,
          last_import_run_id
        ) values (
          l_url_path,
          l_canonical_url,
          l_source_path,
          l_title,
          l_description,
          l_language,
          p_published_at,
          p_updated_at,
          p_tags_json,
          p_body_text,
          l_content_hash,
          'PUBLISHED',
          p_import_run_id
        )
        returning page_id into l_page_id;
    end;

    return l_page_id;
  end upsert_page;

  procedure clear_page_chunks(
    p_page_id in number
  ) is
  begin
    delete from site_page_chunks
     where page_id = p_page_id;
  end clear_page_chunks;

  function embedding_for_text(
    p_text in clob
  ) return vector is
    l_model varchar2(128);
    l_text varchar2(32767);
  begin
    if p_text is null then
      return null;
    end if;

    l_model := app_config_api.get_required_value('EMBEDDING_MODEL');
    l_text := dbms_lob.substr(p_text, 32767, 1);

    return dbms_vector.utl_to_embedding(
      l_text,
      json('{"provider":"database","model":"' || replace(l_model, '"', '\"') || '"}')
    );
  end embedding_for_text;

  function upsert_chunk(
    p_page_id in number,
    p_chunk_seq in number,
    p_chunk_text in clob,
    p_content_hash in varchar2,
    p_heading in varchar2 default null
  ) return number is
    l_chunk_id site_page_chunks.chunk_id%type;
    l_content_hash site_page_chunks.content_hash%type := clean_varchar(p_content_hash, 128);
    l_heading site_page_chunks.heading%type := clean_varchar(p_heading, 500);
    l_existing_hash site_page_chunks.content_hash%type;
    l_embedding site_page_chunks.embedding%type;
  begin
    if p_page_id is null then
      raise_application_error(-20115, 'Page id is required.');
    end if;

    if p_chunk_seq is null or p_chunk_seq <= 0 then
      raise_application_error(-20116, 'Chunk sequence must be greater than zero.');
    end if;

    if p_chunk_text is null then
      raise_application_error(-20117, 'Chunk text is required.');
    end if;

    if l_content_hash is null then
      raise_application_error(-20118, 'Chunk content hash is required.');
    end if;

    begin
      select chunk_id, content_hash
        into l_chunk_id, l_existing_hash
        from site_page_chunks
       where page_id = p_page_id
         and chunk_seq = p_chunk_seq
       for update;

      if l_existing_hash = l_content_hash then
        update site_page_chunks
           set heading = l_heading,
               updated_at = systimestamp
         where chunk_id = l_chunk_id;
      else
        l_embedding := embedding_for_text(p_chunk_text);

        update site_page_chunks
           set heading = l_heading,
               chunk_text = p_chunk_text,
               content_hash = l_content_hash,
               embedding = l_embedding,
               updated_at = systimestamp
         where chunk_id = l_chunk_id;
      end if;
    exception
      when no_data_found then
        l_embedding := embedding_for_text(p_chunk_text);

        insert into site_page_chunks (
          page_id,
          chunk_seq,
          heading,
          chunk_text,
          content_hash,
          embedding
        ) values (
          p_page_id,
          p_chunk_seq,
          l_heading,
          p_chunk_text,
          l_content_hash,
          l_embedding
        )
        returning chunk_id into l_chunk_id;
    end;

    return l_chunk_id;
  end upsert_chunk;

  function snippet_for_chunk(
    p_chunk_text in clob,
    p_max_length in pls_integer default 240
  ) return varchar2 is
    l_text varchar2(32767);
  begin
    l_text := regexp_replace(dbms_lob.substr(p_chunk_text, p_max_length + 80, 1), '\s+', ' ');
    l_text := trim(l_text);

    if length(l_text) > p_max_length then
      return substr(l_text, 1, p_max_length - 1) || '...';
    end if;

    return l_text;
  end snippet_for_chunk;

  function safe_limit(
    p_limit in number
  ) return pls_integer is
  begin
    if p_limit is null then
      return 10;
    end if;

    return least(greatest(trunc(p_limit), 1), 20);
  end safe_limit;

  function search_json(
    p_query in varchar2,
    p_limit in number default 10,
    p_language in varchar2 default null
  ) return clob is
    l_query varchar2(1000) := clean_varchar(p_query, 1000);
    l_limit pls_integer := safe_limit(p_limit);
    l_language site_pages.language%type := clean_varchar(p_language, 20);
    l_query_embedding vector;
    l_items json_array_t := json_array_t();
    l_result json_object_t := json_object_t();
    l_item json_object_t;
    l_index pls_integer := 0;
  begin
    if l_query is null or length(l_query) < 2 then
      raise_application_error(-20130, 'Search query must be at least 2 characters.');
    end if;

    l_query_embedding := embedding_for_text(to_clob(l_query));

    for r in (
      with chunk_scores as (
        select p.page_id,
               p.title,
               p.url_path,
               c.chunk_text,
               vector_distance(c.embedding, l_query_embedding, cosine) as distance
          from site_page_chunks c
          join site_pages p
            on p.page_id = c.page_id
         where p.status = 'PUBLISHED'
           and (l_language is null or p.language = l_language)
           and c.embedding is not null
      ),
      ranked_chunks as (
        select page_id,
               title,
               url_path,
               chunk_text,
               distance,
               row_number() over (
                 partition by page_id
                 order by distance asc
               ) as page_rank
          from chunk_scores
      ),
      page_results as (
        select page_id,
               title,
               url_path,
               chunk_text,
               distance,
               row_number() over (
                 order by distance asc, url_path
               ) as result_rank
          from ranked_chunks
         where page_rank = 1
      )
      select title,
             url_path,
             chunk_text,
             round(1 - least(distance, 1), 6) as score
        from page_results
       where result_rank <= l_limit
       order by result_rank
    ) loop
      l_item := json_object_t();
      l_item.put('title', r.title);
      l_item.put('url', r.url_path);
      l_item.put('snippet', snippet_for_chunk(r.chunk_text));
      l_item.put('score', r.score);
      l_items.append(l_item);
      l_index := l_index + 1;
    end loop;

    l_result.put('items', l_items);
    l_result.put('count', l_index);
    return l_result.to_clob;
  end search_json;
end site_search_api;
/
