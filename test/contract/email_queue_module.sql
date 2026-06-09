-- INTENT:
-- Purpose: Validate transactional email queue behaviour.
-- Approach: Create an isolated subscriber, enqueue confirmation email, process queue paths, and clean up test data.
-- Reason: Prevent regressions in async confirmation delivery and retry/error handling.
-- Expected objects:
--   SUB_EMAIL
--   EMAIL_QUEUE
--   SUBSCRIBERS
--   JOB_PROCESS_EMAIL_QUEUE
-- Risk: Medium
-- Prior history checked: This contract has previous failures and later successful runs in db-history.
-- END INTENT

set serveroutput on size unlimited
set feedback off

alter session disable parallel dml;
alter session disable parallel query;

declare
  l_test_email constant varchar2(320) := 'test+email-queue@yourdomain.com';
  l_sub_id number;
  l_queue_id number;
  l_status email_queue.status%type;
  l_message email_queue.last_error%type;
  l_attempt_count number;
  l_smtp_configured boolean := false;
  l_job_exists number := 0;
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

  procedure cleanup is
  begin
    delete from email_queue
     where subscriber_id in (
       select subscriber_id from subscribers where lower(email) = lower(l_test_email)
     );
    delete from subscribers where lower(email) = lower(l_test_email);
    commit;
  end cleanup;

  procedure restore_job is
  begin
    if l_job_exists > 0 then
      dbms_scheduler.enable('JOB_PROCESS_EMAIL_QUEUE');
    end if;
  exception
    when others then
      null;
  end restore_job;
begin
  dbms_output.put_line('-- EMAIL_QUEUE Contract --');

  l_smtp_configured :=
    app_config_api.get_value('SMTP_HOST') is not null
    and app_config_api.get_value('SMTP_CREDENTIAL_NAME') is not null
    and app_config_api.get_value('EMAIL_FROM') is not null;

  select count(*)
    into l_job_exists
    from user_scheduler_jobs
   where job_name = 'JOB_PROCESS_EMAIL_QUEUE';

  if l_job_exists > 0 then
    dbms_scheduler.disable('JOB_PROCESS_EMAIL_QUEUE', force => true);
  end if;

  cleanup;

  insert into subscribers (
    email,
    first_name,
    status,
    confirm_token,
    unsubscribe_token,
    signup_ip,
    signup_source_url
  ) values (
    l_test_email,
    'Queue',
    'PENDING',
    sub_api.generate_token(),
    sub_api.generate_token(),
    '192.0.2.10',
    'https://example.com/'
  )
  returning subscriber_id into l_sub_id;

  sub_email.enqueue_confirmation(l_sub_id);
  commit;

  select email_queue_id, status, attempt_count
    into l_queue_id, l_status, l_attempt_count
    from email_queue
   where subscriber_id = l_sub_id
     and email_type = 'CONFIRM_SUBSCRIPTION';

  assert('enqueue creates pending row', 'PENDING', l_status);
  assert('enqueue starts with zero attempts', '0', to_char(l_attempt_count));

  sub_email.enqueue_confirmation(l_sub_id);
  commit;

  declare
    l_count number;
  begin
    select count(*)
      into l_count
      from email_queue
     where subscriber_id = l_sub_id
       and email_type = 'CONFIRM_SUBSCRIPTION';
    assert('enqueue is idempotent for active row', '1', to_char(l_count));
  end;

  update email_queue
     set next_attempt_ts = systimestamp - interval '1' minute
   where email_queue_id = l_queue_id;
  commit;

  sub_email.process_queue(1);

  select status, attempt_count, last_error
    into l_status, l_attempt_count, l_message
    from email_queue
   where email_queue_id = l_queue_id;

  assert('processor increments attempt count', '1', to_char(l_attempt_count));

  if l_smtp_configured then
    assert('processor sends row when SMTP is configured', 'SENT', l_status);
    assert('processor clears last error after send', '<<NULL>>', l_message);
  else
    assert('processor records failed send without SMTP config', 'FAILED', l_status);
    assert('processor records missing SMTP config', 'SMTP configuration is incomplete.', l_message);

    sub_email.enqueue_confirmation(l_sub_id);
    commit;

    select status
      into l_status
      from email_queue
     where email_queue_id = l_queue_id;

    assert('enqueue resets failed row for retry', 'PENDING', l_status);
  end if;

  cleanup;
  restore_job;

  dbms_output.put_line('');
  dbms_output.put_line('EMAIL_QUEUE contract complete.');
  dbms_output.put_line('Passed: ' || l_pass);
  dbms_output.put_line('Failed: ' || l_fail);

  if l_fail > 0 then
    raise_application_error(-20999, 'EMAIL_QUEUE contract failed.');
  end if;
exception
  when others then
    cleanup;
    restore_job;
    raise;
end;
/
