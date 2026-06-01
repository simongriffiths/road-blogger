create index idx_analytics_events_path_ts
    on analytics_events (page_path, event_ts);
