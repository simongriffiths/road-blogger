create index idx_analytics_events_origin_ts
    on analytics_events (origin, event_ts);

