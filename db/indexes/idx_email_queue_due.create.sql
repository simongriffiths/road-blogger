create index idx_email_queue_due
    on email_queue (status, next_attempt_ts, email_type);
