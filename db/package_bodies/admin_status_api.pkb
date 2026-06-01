create or replace package body admin_status_api as
  function count_from_query(
    p_sql in varchar2
  ) return number is
    l_count number;
  begin
    execute immediate p_sql into l_count;
    return nvl(l_count, 0);
  exception
    when others then
      return 0;
  end count_from_query;

  function status_json return clob is
    l_result json_object_t := json_object_t();
    l_invalid json_object_t := json_object_t();
    l_config json_object_t := json_object_t();
    l_subscribers json_object_t := json_object_t();
    l_email_queue json_object_t := json_object_t();
    l_analytics json_object_t := json_object_t();
    l_search json_object_t := json_object_t();
    l_status site_search_import_runs.status%type;
    l_started site_search_import_runs.started_at%type;
    l_completed site_search_import_runs.completed_at%type;
    l_null_varchar varchar2(1);
  begin
    l_result.put('generated_at_utc', to_char(systimestamp at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));

    l_invalid.put('count', count_from_query(q'[select count(*) from user_objects where status <> 'VALID']'));
    l_result.put('invalid_objects', l_invalid);

    l_config.put('count', count_from_query(q'[select count(*) from app_config]'));
    l_result.put('config', l_config);

    l_subscribers.put('total', count_from_query(q'[select count(*) from subscribers]'));
    l_subscribers.put('active', count_from_query(q'[select count(*) from subscribers where status = 'ACTIVE']'));
    l_subscribers.put('pending', count_from_query(q'[select count(*) from subscribers where status = 'PENDING']'));
    l_subscribers.put('unsubscribed', count_from_query(q'[select count(*) from subscribers where status = 'UNSUBSCRIBED']'));
    l_subscribers.put('suppressed', count_from_query(q'[select count(*) from suppression_list]'));
    l_result.put('subscribers', l_subscribers);

    l_email_queue.put('pending', count_from_query(q'[select count(*) from email_queue where status = 'PENDING']'));
    l_email_queue.put('in_progress', count_from_query(q'[select count(*) from email_queue where status = 'IN_PROGRESS']'));
    l_email_queue.put('sent', count_from_query(q'[select count(*) from email_queue where status = 'SENT']'));
    l_email_queue.put('failed', count_from_query(q'[select count(*) from email_queue where status = 'FAILED']'));
    l_result.put('email_queue', l_email_queue);

    l_analytics.put('events', count_from_query(q'[select count(*) from analytics_events]'));
    l_result.put('analytics', l_analytics);

    l_search.put('pages', count_from_query(q'[select count(*) from site_pages where status = 'PUBLISHED']'));
    l_search.put('stale_pages', count_from_query(q'[select count(*) from site_pages where status = 'STALE']'));
    l_search.put('chunks', count_from_query(q'[select count(*) from site_page_chunks]'));
    l_search.put('embedded_chunks', count_from_query(q'[select count(*) from site_page_chunks where embedding is not null]'));

    begin
      select status, started_at, completed_at
        into l_status, l_started, l_completed
        from site_search_import_runs
       order by started_at desc
       fetch first 1 row only;

      l_search.put('latest_import_status', l_status);
      l_search.put('latest_import_started_at_utc', to_char(l_started at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
      l_search.put('latest_import_completed_at_utc', case
        when l_completed is null then null
        else to_char(l_completed at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
      end);
    exception
      when no_data_found then
        l_search.put('latest_import_status', l_null_varchar);
        l_search.put('latest_import_started_at_utc', l_null_varchar);
        l_search.put('latest_import_completed_at_utc', l_null_varchar);
    end;

    l_result.put('search', l_search);

    return l_result.to_clob;
  end status_json;
end admin_status_api;
/
