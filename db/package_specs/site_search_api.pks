create or replace package site_search_api as
  function begin_import(
    p_source_label in varchar2 default null
  ) return number;

  procedure complete_import(
    p_import_run_id in number
  );

  procedure fail_import(
    p_import_run_id in number,
    p_error_message in varchar2
  );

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
  ) return number;

  procedure clear_page_chunks(
    p_page_id in number
  );

  function upsert_chunk(
    p_page_id in number,
    p_chunk_seq in number,
    p_chunk_text in clob,
    p_content_hash in varchar2,
    p_heading in varchar2 default null
  ) return number;

  function embedding_for_text(
    p_text in clob
  ) return vector;

  function search_json(
    p_query in varchar2,
    p_limit in number default 10,
    p_language in varchar2 default null
  ) return clob;
end site_search_api;
/
