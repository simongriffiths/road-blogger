create index idx_analytics_events_host_ts
    on analytics_events (x_forwarded_host, request_host, event_ts);

