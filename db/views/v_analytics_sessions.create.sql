create or replace view v_analytics_sessions as
select coalesce(
         nullif(origin, ''),
         nullif(x_forwarded_host, ''),
         nullif(request_host, ''),
         '(unknown)'
       ) as source_context,
       session_id,
       min(session_started_at) as session_started_at,
       count(*) as pageview_count,
       count(distinct page_path) as distinct_page_count,
       min(event_ts) as first_event_ts,
       max(event_ts) as last_event_ts,
       max(session_page_seq) as max_session_page_seq
  from analytics_events
 where session_id is not null
 group by coalesce(
         nullif(origin, ''),
         nullif(x_forwarded_host, ''),
         nullif(request_host, ''),
         '(unknown)'
       ),
       session_id;

