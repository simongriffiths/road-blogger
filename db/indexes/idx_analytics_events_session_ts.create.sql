create index idx_analytics_events_session_ts
    on analytics_events (session_id, event_ts);

