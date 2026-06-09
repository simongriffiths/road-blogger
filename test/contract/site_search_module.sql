-- INTENT:
-- Purpose: Validate site search import and query behaviour.
-- Approach: Exercise import runs, page/chunk upserts, stale content handling, and search API responses.
-- Reason: Protect Hugo indexing and search endpoint behaviour from schema and package regressions.
-- Expected objects:
--   SITE_SEARCH_API
--   SITE_SEARCH_IMPORT_RUNS
--   SITE_PAGES
--   SITE_PAGE_CHUNKS
-- Risk: Medium
-- Prior history checked: This contract has previous failures and later successful runs in db-history.
-- END INTENT

set serveroutput on size unlimited
set feedback off

alter session disable parallel dml;
alter session disable parallel query;

declare
  l_pass number := 0;
  l_fail number := 0;
  l_run_id number;
  l_failed_run_id number;
  l_page_id number;
  l_same_page_id number;
  l_chunk_id number;
  l_same_chunk_id number;
  l_changed_chunk_id number;
  l_stale_run_id number;
  l_stale_page_id number;
  l_result clob;
  l_count number;
  l_status varchar2(20);

  procedure assert(
    p_test     in varchar2,
    p_expected in varchar2,
    p_actual   in varchar2
  ) is
  begin
    if nvl(p_actual, '<<NULL>>') = p_expected then
      dbms_output.put_line('  PASS: ' || p_test);
      l_pass := l_pass + 1;
    else
      dbms_output.put_line('  FAIL: ' || p_test);
      dbms_output.put_line('        Expected: ' || p_expected);
      dbms_output.put_line('        Actual:   ' || nvl(p_actual, '<<NULL>>'));
      l_fail := l_fail + 1;
    end if;
  end assert;

  procedure assert_number(
    p_test     in varchar2,
    p_expected in number,
    p_actual   in number
  ) is
  begin
    assert(p_test, to_char(p_expected), to_char(p_actual));
  end assert_number;
begin
  dbms_output.put_line('-- SITE_SEARCH Contract --');

  delete from site_pages where url_path like '/contract-search/%';
  delete from site_search_import_runs where source_label like 'contract-search%';

  app_config_api.set_value('EMBEDDING_PROVIDER', 'database');
  app_config_api.set_value('EMBEDDING_MODEL', 'ALL_MINILM_L12_V2');
  app_config_api.set_value('EMBEDDING_DIMENSIONS', '384');
  app_config_api.set_value('EMBEDDING_DISTANCE', 'COSINE');

  select count(*)
    into l_count
    from user_mining_models
   where model_name = app_config_api.get_value('EMBEDDING_MODEL');

  assert_number('Configured embedding model exists', 1, l_count);

  select count(*)
    into l_count
    from user_indexes
   where index_name = 'IDX_SITE_PAGE_CHUNKS_EMBEDDING_HNSW'
     and index_type = 'VECTOR'
     and status = 'VALID';

  assert_number('Vector index exists', 1, l_count);

  l_run_id := site_search_api.begin_import('contract-search');

  select status
    into l_status
    from site_search_import_runs
   where import_run_id = l_run_id;

  assert('begin_import creates running run', 'RUNNING', l_status);

  l_page_id := site_search_api.upsert_page(
    p_import_run_id => l_run_id,
    p_url_path => '/contract-search/example/',
    p_title => 'Contract Search Example',
    p_content_hash => 'page-hash-1',
    p_canonical_url => 'https://example.com/contract-search/example/',
    p_source_path => 'content/posts/example.md',
    p_description => 'Contract test page',
    p_language => 'en',
    p_tags_json => to_clob('["oracle","search"]'),
    p_body_text => to_clob('This is a short contract test page about Oracle vector search.')
  );

  l_same_page_id := site_search_api.upsert_page(
    p_import_run_id => l_run_id,
    p_url_path => '/contract-search/example/',
    p_title => 'Contract Search Example Updated',
    p_content_hash => 'page-hash-2',
    p_body_text => to_clob('Updated contract test page about Oracle vector search.')
  );

  assert_number('upsert_page reuses existing page', l_page_id, l_same_page_id);

  select count(*)
    into l_count
    from site_pages
   where url_path = '/contract-search/example/'
     and title = 'Contract Search Example Updated'
     and content_hash = 'page-hash-2'
     and status = 'PUBLISHED';

  assert_number('upsert_page updates page metadata', 1, l_count);

  site_search_api.clear_page_chunks(l_page_id);

  l_chunk_id := site_search_api.upsert_chunk(
    p_page_id => l_page_id,
    p_chunk_seq => 1,
    p_chunk_text => to_clob('Oracle AI Database can generate embeddings inside the database.'),
    p_content_hash => 'chunk-hash-1',
    p_heading => 'Embeddings'
  );

  select count(*)
    into l_count
    from site_page_chunks
   where chunk_id = l_chunk_id
     and embedding is not null;

  assert_number('upsert_chunk stores embedding', 1, l_count);

  l_same_chunk_id := site_search_api.upsert_chunk(
    p_page_id => l_page_id,
    p_chunk_seq => 1,
    p_chunk_text => to_clob('Oracle AI Database can generate embeddings inside the database.'),
    p_content_hash => 'chunk-hash-1',
    p_heading => 'Embeddings Updated'
  );

  assert_number('upsert_chunk reuses same chunk for same sequence', l_chunk_id, l_same_chunk_id);

  l_changed_chunk_id := site_search_api.upsert_chunk(
    p_page_id => l_page_id,
    p_chunk_seq => 1,
    p_chunk_text => to_clob('ROAD Blogger stores semantic search chunks in Oracle AI Database.'),
    p_content_hash => 'chunk-hash-2',
    p_heading => 'Semantic Search'
  );

  assert_number('upsert_chunk updates same chunk when hash changes', l_chunk_id, l_changed_chunk_id);

  site_search_api.complete_import(l_run_id);

  select status
    into l_status
    from site_search_import_runs
   where import_run_id = l_run_id;

  assert('complete_import marks run complete', 'COMPLETE', l_status);

  select pages_seen
    into l_count
    from site_search_import_runs
   where import_run_id = l_run_id;

  assert_number('complete_import records page count', 1, l_count);

  select chunks_seen
    into l_count
    from site_search_import_runs
   where import_run_id = l_run_id;

  assert_number('complete_import records chunk count', 1, l_count);

  l_failed_run_id := site_search_api.begin_import('contract-search-failed');
  site_search_api.fail_import(l_failed_run_id, 'contract failure');

  select status
    into l_status
    from site_search_import_runs
   where import_run_id = l_failed_run_id;

  assert('fail_import marks run failed', 'FAILED', l_status);

  begin
    l_same_page_id := site_search_api.upsert_page(
      p_import_run_id => l_run_id,
      p_url_path => '/contract-search/closed-run/',
      p_title => 'Closed Run',
      p_content_hash => 'closed-run'
    );
    assert('closed import rejects page upsert', 'RAISED', 'RETURNED');
  exception
    when others then
  assert('closed import rejects page upsert', '-20111', to_char(sqlcode));
  end;

  l_stale_run_id := site_search_api.begin_import('contract-search-stale');
  l_stale_page_id := site_search_api.upsert_page(
    p_import_run_id => l_stale_run_id,
    p_url_path => '/contract-search/current-only/',
    p_title => 'Current Only',
    p_content_hash => 'current-only'
  );
  site_search_api.complete_import(l_stale_run_id);

  select count(*)
    into l_count
    from site_pages
   where page_id = l_page_id
     and status = 'STALE';

  assert_number('complete_import marks missing previous pages stale', 1, l_count);

  rollback;

  l_run_id := site_search_api.begin_import('contract-search-query');
  l_page_id := site_search_api.upsert_page(
    p_import_run_id => l_run_id,
    p_url_path => '/contract-search/query-page/',
    p_title => 'Query Page',
    p_content_hash => 'query-page',
    p_language => 'en'
  );
  l_chunk_id := site_search_api.upsert_chunk(
    p_page_id => l_page_id,
    p_chunk_seq => 1,
    p_chunk_text => to_clob('Oracle semantic search uses vector embeddings to find relevant blog pages.'),
    p_content_hash => 'query-chunk'
  );
  site_search_api.complete_import(l_run_id);

  l_result := site_search_api.search_json('oracle semantic search', 5);
  assert('search_json returns count', '1', json_value(l_result, '$.count'));
  assert('search_json returns matching title', 'Query Page', json_value(l_result, '$.items[0].title'));
  assert('search_json returns matching URL', '/contract-search/query-page/', json_value(l_result, '$.items[0].url'));

  l_result := site_search_api.search_json('oracle semantic search', 5, 'ro');
  assert('search_json filters by language', '0', json_value(l_result, '$.count'));

  begin
    l_result := site_search_api.search_json('x', 5);
    assert('short search query raises', 'RAISED', 'RETURNED');
  exception
    when others then
      assert('short search query raises', '-20130', to_char(sqlcode));
  end;

  rollback;

  dbms_output.put_line('');
  dbms_output.put_line('SITE_SEARCH contract complete.');
  dbms_output.put_line('Passed: ' || l_pass);
  dbms_output.put_line('Failed: ' || l_fail);

  if l_fail > 0 then
    raise_application_error(-20999, 'SITE_SEARCH contract failed.');
  end if;
end;
/
