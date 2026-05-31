create or replace view v_analytics_top_pages as
select page_path,
       max(page_title) keep (dense_rank last order by event_ts) as latest_title,
       count(*) as view_count,
       max(event_ts) as last_view_ts
  from analytics_events
 where page_path is not null
 group by page_path;
