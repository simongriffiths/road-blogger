-- INTENT:
-- Purpose: Validate the admin status JSON contract.
-- Approach: Execute package-level checks for JSON shape and expected summary fields.
-- Reason: Protect the admin UI/status endpoint from schema and package regressions.
-- Expected objects:
--   ADMIN_STATUS_API
-- Risk: Low
-- Prior history checked: This contract has previous failures and later successful runs in db-history.
-- END INTENT

set serveroutput on size unlimited
set feedback off

alter session disable parallel dml;
alter session disable parallel query;

declare
  l_pass number := 0;
  l_fail number := 0;
  l_json clob;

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
  dbms_output.put_line('-- ADMIN_STATUS Contract --');

  l_json := admin_status_api.status_json;

  assert('status_json emits JSON', 'Y', case when l_json is not null and json_exists(l_json, '$') then 'Y' else 'N' end);
  assert('invalid object count present', 'Y', case when json_exists(l_json, '$.invalid_objects.count') then 'Y' else 'N' end);
  assert('config count present', 'Y', case when json_exists(l_json, '$.config.count') then 'Y' else 'N' end);
  assert('subscriber total present', 'Y', case when json_exists(l_json, '$.subscribers.total') then 'Y' else 'N' end);
  assert('email queue failed count present', 'Y', case when json_exists(l_json, '$.email_queue.failed') then 'Y' else 'N' end);
  assert('analytics events count present', 'Y', case when json_exists(l_json, '$.analytics.events') then 'Y' else 'N' end);
  assert('search pages count present', 'Y', case when json_exists(l_json, '$.search.pages') then 'Y' else 'N' end);
  assert('search embedded chunks count present', 'Y', case when json_exists(l_json, '$.search.embedded_chunks') then 'Y' else 'N' end);

  dbms_output.put_line('');
  dbms_output.put_line('ADMIN_STATUS contract complete.');
  dbms_output.put_line('Passed: ' || l_pass);
  dbms_output.put_line('Failed: ' || l_fail);

  if l_fail > 0 then
    raise_application_error(-20999, 'ADMIN_STATUS contract failed.');
  end if;
end;
/
