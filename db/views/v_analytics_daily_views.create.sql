create or replace view v_analytics_daily_views as
select trunc(cast(event_ts at time zone 'UTC' as timestamp)) as view_date_utc,
       count(*) as view_count
  from analytics_events
 group by trunc(cast(event_ts at time zone 'UTC' as timestamp));
