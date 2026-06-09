whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Add host-context columns and indexes to analytics events.
-- Approach: Apply guarded DDL for request host and forwarded host metadata.
-- Reason: Analytics needs to distinguish traffic by public host when multiple front doors feed the same ORDS schema.
-- Expected objects:
--   ANALYTICS_EVENTS.REQUEST_HOST
--   ANALYTICS_EVENTS.X_FORWARDED_HOST
--   IDX_ANALYTICS_EVENTS_HOST_TS
-- Risk: Medium
-- Prior history checked: Previous host-context upgrade runs were successful or non-failing in db-history.
-- END INTENT

prompt === upgrade analytics host context ===

declare
  procedure add_column_if_missing(
    p_column_name in varchar2,
    p_definition  in varchar2
  ) is
    l_count number;
  begin
    select count(*)
      into l_count
      from user_tab_columns
     where table_name = 'ANALYTICS_EVENTS'
       and column_name = upper(p_column_name);

    if l_count = 0 then
      execute immediate 'alter table analytics_events add (' || p_definition || ')';
    end if;
  end add_column_if_missing;
begin
  add_column_if_missing('REQUEST_HOST', 'request_host varchar2(255 char)');
  add_column_if_missing('X_FORWARDED_HOST', 'x_forwarded_host varchar2(255 char)');
end;
/

comment on column analytics_events.request_host is 'HTTP Host header received by ORDS or the front door.';
comment on column analytics_events.x_forwarded_host is 'Forwarded public host when supplied by a front door such as Cloudflare.';

declare
  procedure create_index_if_missing(
    p_index_name in varchar2,
    p_sql        in varchar2
  ) is
    l_count number;
  begin
    select count(*)
      into l_count
      from user_indexes
     where index_name = upper(p_index_name);

    if l_count = 0 then
      execute immediate p_sql;
    end if;
  end create_index_if_missing;
begin
  create_index_if_missing(
    'IDX_ANALYTICS_EVENTS_ORIGIN_TS',
    'create index idx_analytics_events_origin_ts on analytics_events (origin, event_ts)'
  );
  create_index_if_missing(
    'IDX_ANALYTICS_EVENTS_HOST_TS',
    'create index idx_analytics_events_host_ts on analytics_events (x_forwarded_host, request_host, event_ts)'
  );
end;
/

@@../views/v_analytics_source_pages.create.sql
@@../package_specs/blog_analytics_api.pks
@@../package_bodies/blog_analytics_api.pkb
@@../../api/modules/analytics/module.create.sql
@@../../api/modules/admin/module.create.sql

prompt === analytics host context upgrade complete ===
