create index idx_email_queue_subscriber
    on email_queue (subscriber_id, email_type, status);
