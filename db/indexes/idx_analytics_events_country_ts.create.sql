create index idx_analytics_events_country_ts
    on analytics_events (cf_ipcountry, event_ts);
