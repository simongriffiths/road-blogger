-- ============================================================
-- Retry failed confirmation emails after Email Delivery setup.
-- Run as the ROAD Blogger application schema.
-- ============================================================

set pagesize 100
set linesize 220
column email format a44
column status format a14
column last_error format a80

update email_queue
   set status = 'PENDING',
       next_attempt_ts = systimestamp,
       last_error = null,
       updated_ts = systimestamp
 where status = 'FAILED'
   and email_type = 'CONFIRM_SUBSCRIPTION';

commit;

begin
  sub_email.process_queue(10);
end;
/

select s.email,
       q.status,
       q.attempt_count,
       q.last_attempt_ts,
       q.last_error
  from email_queue q
  join subscribers s on s.subscriber_id = q.subscriber_id
 where q.email_type = 'CONFIRM_SUBSCRIPTION'
 order by q.updated_ts desc
 fetch first 20 rows only;
