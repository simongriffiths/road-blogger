create or replace view v_search_index_status as
select p.status,
       count(*) as page_count,
       sum((
         select count(*)
           from site_page_chunks c
          where c.page_id = p.page_id
       )) as chunk_count,
       sum((
         select count(*)
           from site_page_chunks c
          where c.page_id = p.page_id
            and c.embedding is not null
       )) as embedded_chunk_count,
       min(p.last_indexed_at) as oldest_indexed_at,
       max(p.last_indexed_at) as newest_indexed_at
  from site_pages p
 group by p.status;
