create or replace view v_analytics_countries as
select nvl(nullif(cf_ipcountry, ''), 'XX') as country_code,
       count(*) as view_count,
       max(event_ts) as last_view_ts
  from analytics_events
 group by nvl(nullif(cf_ipcountry, ''), 'XX');
