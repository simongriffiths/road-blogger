create or replace view v_analytics_referrers as
select nvl(nullif(referrer, ''), '(direct)') as referrer,
       count(*) as view_count,
       max(event_ts) as last_view_ts
  from analytics_events
 group by nvl(nullif(referrer, ''), '(direct)');
