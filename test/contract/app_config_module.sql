-- INTENT:
-- Purpose: Validate application configuration package behaviour.
-- Approach: Exercise APP_CONFIG_API read/write, normalisation, and required-value assertions.
-- Reason: Configuration is shared by public APIs, admin status, search, analytics, and email delivery.
-- Expected objects:
--   APP_CONFIG_API
--   APP_CONFIG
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

  procedure assert_bool(
    p_test     in varchar2,
    p_expected in boolean,
    p_actual   in boolean
  ) is
  begin
    assert(
      p_test,
      case when p_expected then 'TRUE' else 'FALSE' end,
      case when p_actual then 'TRUE' else 'FALSE' end
    );
  end assert_bool;
begin
  dbms_output.put_line('-- APP_CONFIG Contract --');

  app_config_api.set_value('contract_test_key', 'contract-value');
  assert('set_value normalises keys', 'contract-value', app_config_api.get_value('CONTRACT_TEST_KEY'));
  assert('get_value normalises lookup keys', 'contract-value', app_config_api.get_value(' contract_test_key '));

  app_config_api.set_value('CONTRACT_TEST_KEY', 'updated-value');
  assert('set_value updates existing keys', 'updated-value', app_config_api.get_required_value('CONTRACT_TEST_KEY'));

  app_config_api.set_value('CONTRACT_TEST_NULL', null);
  assert('nullable optional value returns null', '<<NULL>>', app_config_api.get_value('CONTRACT_TEST_NULL'));

  assert('missing key returns null', '<<NULL>>', app_config_api.get_value('MISSING_CONTRACT_TEST_KEY'));

  begin
    declare
      l_value varchar2(32767);
    begin
      l_value := app_config_api.get_required_value('MISSING_CONTRACT_TEST_KEY');
      assert('required missing key raises', 'RAISED', 'RETURNED');
    end;
  exception
    when others then
      assert('required missing key raises', '-20001', to_char(sqlcode));
  end;

  app_config_api.set_value('ALLOWED_ORIGINS', '["https://example.com","https://www.example.com"]');
  assert_bool('allowed origin exact match', true, app_config_api.is_origin_allowed('https://example.com'));
  assert_bool('allowed origin trims input', true, app_config_api.is_origin_allowed(' https://www.example.com '));
  assert_bool('unknown origin rejected', false, app_config_api.is_origin_allowed('https://evil.example'));
  assert_bool('null origin rejected', false, app_config_api.is_origin_allowed(null));

  app_config_api.set_value('ALLOWED_ORIGINS', 'not json');
  assert_bool('invalid allowlist fails closed', false, app_config_api.is_origin_allowed('https://example.com'));

  delete from app_config where config_key in ('CONTRACT_TEST_KEY', 'CONTRACT_TEST_NULL');
  rollback;

  dbms_output.put_line('');
  dbms_output.put_line('APP_CONFIG contract complete.');
  dbms_output.put_line('Passed: ' || l_pass);
  dbms_output.put_line('Failed: ' || l_fail);

  if l_fail > 0 then
    raise_application_error(-20999, 'APP_CONFIG contract failed.');
  end if;
end;
/
