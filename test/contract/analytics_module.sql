-- INTENT:
-- Purpose: Validate analytics package behaviour and allowed-origin handling.
-- Approach: Exercise analytics contract assertions while preserving and restoring app configuration.
-- Reason: Prevent regressions in pageview tracking, host/session context, and analytics API responses.
-- Expected objects:
--   BLOG_ANALYTICS_API
--   ANALYTICS_EVENTS
--   APP_CONFIG
-- Risk: Medium
-- Prior history checked: Previous analytics contract runs were successful in db-history.
-- END INTENT

set serveroutput on size unlimited
set feedback off

alter session disable parallel dml;
alter session disable parallel query;

declare
  l_pass number := 0;
  l_fail number := 0;
  l_old_origins clob;
  l_had_origins varchar2(1) := 'N';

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

  procedure restore_config is
  begin
    if l_had_origins = 'Y' then
      app_config_api.set_value('ALLOWED_ORIGINS', l_old_origins);
    else
      delete from app_config where config_key = 'ALLOWED_ORIGINS';
    end if;
    commit;
  end restore_config;
begin
  dbms_output.put_line('-- ANALYTICS Contract --');

  l_old_origins := app_config_api.get_clob('ALLOWED_ORIGINS');
  if l_old_origins is not null then
    l_had_origins := 'Y';
  end if;

  app_config_api.set_value('ALLOWED_ORIGINS', '["https://example.com"]');

  delete from analytics_events where page_path like '/analytics-test%';
  commit;

  assert(
    'Configured origin is allowed',
    'https://example.com',
    blog_analytics_api.cors_origin('https://example.com')
  );

  assert(
    'Unexpected origin is not allowed',
    'Y',
    case when blog_analytics_api.cors_origin('https://evil.example') is null then 'Y' else 'N' end
  );

  blog_analytics_api.record_pageview(
    p_body             => '{"path":"/analytics-test","title":"Analytics Test","referrer":"https://referrer.example/","language":"en-GB","screen_width":1280,"screen_height":720,"timezone":"Europe/London","event_ts":"2026-01-01T00:00:00.000Z","session_id":"contract-session-1","session_started_at":"2026-01-01T00:00:00.000Z","session_page_seq":1}',
    p_user_agent       => 'analytics-contract-test',
    p_remote_addr      => '192.0.2.1',
    p_cf_connecting_ip => '198.51.100.1',
    p_cf_ipcountry     => 'gb',
    p_cf_ray           => 'contract-ray',
    p_x_forwarded_for  => '198.51.100.1, 203.0.113.1',
    p_origin           => 'https://example.com',
    p_accept_language  => 'en-GB,en;q=0.9',
    p_request_host     => 'ords.example.internal',
    p_x_forwarded_host => 'www.example.com, fallback.example.com'
  );

  blog_analytics_api.record_pageview(
    p_body             => '{"path":"/analytics-test-2","title":"Analytics Test 2","referrer":"https://referrer.example/","language":"en-GB","screen_width":1280,"screen_height":720,"timezone":"Europe/London","event_ts":"2026-01-01T00:00:01.000Z","session_id":"contract-session-1","session_started_at":"2026-01-01T00:00:00.000Z","session_page_seq":2}',
    p_user_agent       => 'analytics-contract-test',
    p_remote_addr      => '192.0.2.1',
    p_cf_connecting_ip => '198.51.100.1',
    p_cf_ipcountry     => 'gb',
    p_cf_ray           => 'contract-ray-2',
    p_x_forwarded_for  => '198.51.100.1, 203.0.113.1',
    p_origin           => 'https://example.com',
    p_accept_language  => 'en-GB,en;q=0.9',
    p_request_host     => 'ords.example.internal',
    p_x_forwarded_host => 'www.example.com'
  );

  declare
    l_count number;
    l_ip varchar2(45);
    l_cc varchar2(2);
    l_request_host varchar2(255);
    l_forwarded_host varchar2(255);
    l_session_id varchar2(64);
    l_session_page_seq number;
  begin
    select count(*), max(request_ip), max(cf_ipcountry), max(request_host), max(x_forwarded_host), max(session_id), max(session_page_seq)
      into l_count, l_ip, l_cc, l_request_host, l_forwarded_host, l_session_id, l_session_page_seq
      from analytics_events
     where page_path = '/analytics-test';

    assert('Pageview event inserted', '1', to_char(l_count));
    assert('Cloudflare IP preferred', '198.51.100.1', l_ip);
    assert('Country normalized uppercase', 'GB', l_cc);
    assert('Request host stored', 'ords.example.internal', l_request_host);
    assert('First forwarded host stored', 'www.example.com', l_forwarded_host);
    assert('Session id stored', 'contract-session-1', l_session_id);
    assert('Session page sequence stored', '1', to_char(l_session_page_seq));
  end;

  declare l_count number; begin
    select view_count into l_count
      from v_analytics_top_pages
     where page_path = '/analytics-test';
    assert('Top pages view includes test page', '1', to_char(l_count));
  end;

  declare l_count number; begin
    select view_count into l_count
      from v_analytics_source_pages
     where source_context = 'https://example.com'
       and page_path = '/analytics-test';
    assert('Source pages view includes test source', '1', to_char(l_count));
  end;

  declare l_count number; begin
    select pageview_count into l_count
      from v_analytics_sessions
     where source_context = 'https://example.com'
       and session_id = 'contract-session-1';
    assert('Sessions view counts pageviews in session', '2', to_char(l_count));
  end;

  declare l_count number; begin
    select max_session_page_seq into l_count
      from v_analytics_sessions
     where source_context = 'https://example.com'
       and session_id = 'contract-session-1';
    assert('Sessions view tracks max page sequence', '2', to_char(l_count));
  end;

  declare l_count number; begin
    select view_count into l_count
      from v_analytics_referrers
     where referrer = 'https://referrer.example/';
    assert('Referrers view includes test referrer', '2', to_char(l_count));
  end;

  declare l_count number; begin
    select view_count into l_count
      from v_analytics_countries
     where country_code = 'GB';
    assert('Countries view includes test country', '2', to_char(l_count));
  end;

  delete from analytics_events where page_path like '/analytics-test%';
  restore_config;

  dbms_output.put_line('');
  dbms_output.put_line('ANALYTICS contract complete.');
  dbms_output.put_line('Passed: ' || l_pass);
  dbms_output.put_line('Failed: ' || l_fail);

  if l_fail > 0 then
    raise_application_error(-20999, 'ANALYTICS contract failed.');
  end if;
exception
  when others then
    delete from analytics_events where page_path like '/analytics-test%';
    restore_config;
    raise;
end;
/
