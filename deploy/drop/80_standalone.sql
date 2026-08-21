whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === remove the ORDS JWT profile ===

-- Teardown counterpart to the profile registered by 80_standalone.generated.sql. Removing it means
-- ORDS can no longer validate any Auth0 token, so every protected endpoint returns 401 until the
-- create side is run again.
begin
  ords_security.delete_jwt_profile;
exception
  when others then
    dbms_output.put_line('Note: JWT profile may not exist - ' || sqlerrm);
end;
/

prompt === drop standalone database objects ===
begin
  for j in (
    select job_name
      from user_scheduler_jobs
     where job_name in (
       'JOB_PROCESS_SEND_QUEUE',
       'JOB_PROCESS_EMAIL_QUEUE',
       'JOB_PURGE_PENDING_SUBS',
       'JOB_PURGE_RATE_LIMIT_LOG'
     )
  ) loop
    dbms_scheduler.drop_job(j.job_name, force => true);
  end loop;
end;
/
