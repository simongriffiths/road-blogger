create or replace view v_email_queue_summary as
select email_type,
       status,
       count(*) as row_count,
       min(next_attempt_ts) as next_attempt_ts,
       max(updated_ts) as last_updated_ts
  from email_queue
 group by email_type, status;
