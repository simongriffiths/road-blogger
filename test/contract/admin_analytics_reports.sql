-- INTENT:
-- Purpose: Validate date-range and source-context analytics report semantics for admin reports.
-- Approach: Seed isolated analytics events and assert recent/source filtered rollups.
-- Reason: Protect the admin statistics UI from misleading date-range report regressions.
-- Expected objects:
--   ANALYTICS_EVENTS
-- Risk: Low
-- Prior history checked: Analytics/admin report and ORDS deployment history reviewed in db-history.
-- END INTENT

set serveroutput on size unlimited
set feedback off

alter session disable parallel dml;
alter session disable parallel query;

declare
  l_pass number := 0;
  l_fail number := 0;
  l_recent_cutoff timestamp := trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - 6;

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

begin
  dbms_output.put_line('-- ADMIN ANALYTICS REPORTS Contract --');

  delete from analytics_events where page_path like '/admin-analytics-range-test%';

  insert into analytics_events (
    event_ts,
    session_id,
    session_started_at,
    session_page_seq,
    page_path,
    page_title,
    referrer,
    cf_ipcountry,
    origin
  ) values (
    systimestamp - interval '1' day,
    'admin-range-session-a',
    '2026-06-01T00:00:00.000Z',
    1,
    '/admin-analytics-range-test-a',
    'Range Test A',
    'https://referrer-a.example/',
    'GB',
    'https://source-a.example'
  );

  insert into analytics_events (
    event_ts,
    session_id,
    session_started_at,
    session_page_seq,
    page_path,
    page_title,
    referrer,
    cf_ipcountry,
    origin
  ) values (
    systimestamp - interval '2' day,
    'admin-range-session-a',
    '2026-06-01T00:00:00.000Z',
    2,
    '/admin-analytics-range-test-a',
    'Range Test A',
    'https://referrer-a.example/',
    'GB',
    'https://source-a.example'
  );

  insert into analytics_events (
    event_ts,
    session_id,
    session_started_at,
    session_page_seq,
    page_path,
    page_title,
    referrer,
    cf_ipcountry,
    origin
  ) values (
    systimestamp - interval '2' day,
    'admin-range-session-b',
    '2026-06-01T00:00:00.000Z',
    1,
    '/admin-analytics-range-test-b',
    'Range Test B',
    'https://referrer-b.example/',
    'US',
    'https://source-b.example'
  );

  insert into analytics_events (
    event_ts,
    session_id,
    session_started_at,
    session_page_seq,
    page_path,
    page_title,
    referrer,
    cf_ipcountry,
    origin
  ) values (
    systimestamp - interval '40' day,
    'admin-range-session-old',
    '2026-05-01T00:00:00.000Z',
    1,
    '/admin-analytics-range-test-old',
    'Range Test Old',
    'https://referrer-old.example/',
    'GB',
    'https://source-a.example'
  );

  commit;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from analytics_events
     where page_path like '/admin-analytics-range-test%'
       and cast(event_ts at time zone 'UTC' as timestamp) >= l_recent_cutoff;

    assert('Recent range excludes old events', '3', to_char(l_count));
  end;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from analytics_events
     where origin = 'https://source-a.example'
       and cast(event_ts at time zone 'UTC' as timestamp) >= l_recent_cutoff;

    assert('Source-filtered daily count', '2', to_char(l_count));
  end;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from analytics_events
     where page_path = '/admin-analytics-range-test-a'
       and origin = 'https://source-a.example'
       and cast(event_ts at time zone 'UTC' as timestamp) >= l_recent_cutoff;

    assert('Source-filtered top page count', '2', to_char(l_count));
  end;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from analytics_events
     where nvl(nullif(referrer, ''), '(direct)') = 'https://referrer-a.example/'
       and origin = 'https://source-a.example'
       and cast(event_ts at time zone 'UTC' as timestamp) >= l_recent_cutoff;

    assert('Source-filtered referrer count', '2', to_char(l_count));
  end;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from analytics_events
     where nvl(nullif(cf_ipcountry, ''), 'XX') = 'US'
       and origin = 'https://source-b.example'
       and cast(event_ts at time zone 'UTC' as timestamp) >= l_recent_cutoff;

    assert('Source-filtered country count', '1', to_char(l_count));
  end;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from analytics_events
     where session_id = 'admin-range-session-a'
       and origin = 'https://source-a.example'
       and cast(event_ts at time zone 'UTC' as timestamp) >= l_recent_cutoff;

    assert('Source-filtered session pageview count', '2', to_char(l_count));
  end;

  delete from analytics_events where page_path like '/admin-analytics-range-test%';
  commit;

  dbms_output.put_line('');
  dbms_output.put_line('ADMIN ANALYTICS REPORTS contract complete.');
  dbms_output.put_line('Passed: ' || l_pass);
  dbms_output.put_line('Failed: ' || l_fail);

  if l_fail > 0 then
    raise_application_error(-20999, 'ADMIN ANALYTICS REPORTS contract failed.');
  end if;
exception
  when others then
    delete from analytics_events where page_path like '/admin-analytics-range-test%';
    commit;
    raise;
end;
/
