whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Add browser session context to analytics events.
-- Approach: Apply guarded DDL for session identifier, session start, and page sequence metadata.
-- Reason: Analytics needs anonymous session grouping and within-session page ordering.
-- Expected objects:
--   ANALYTICS_EVENTS.SESSION_ID
--   ANALYTICS_EVENTS.SESSION_STARTED_AT
--   ANALYTICS_EVENTS.SESSION_PAGE_SEQ
--   IDX_ANALYTICS_EVENTS_SESSION_TS
-- Risk: Medium
-- Prior history checked: Previous session-context upgrade run was successful in db-history.
-- END INTENT

prompt === upgrade analytics session context ===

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
  add_column_if_missing('SESSION_ID', 'session_id varchar2(64 char)');
  add_column_if_missing('SESSION_STARTED_AT', 'session_started_at varchar2(64 char)');
  add_column_if_missing('SESSION_PAGE_SEQ', 'session_page_seq number');
end;
/

comment on column analytics_events.session_id is 'Anonymous browser session identifier generated and stored in sessionStorage.';
comment on column analytics_events.session_started_at is 'Client-generated session start timestamp, stored as supplied.';
comment on column analytics_events.session_page_seq is 'Client-generated pageview sequence within the browser session.';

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
    'IDX_ANALYTICS_EVENTS_SESSION_TS',
    'create index idx_analytics_events_session_ts on analytics_events (session_id, event_ts)'
  );
end;
/

@@../views/v_analytics_sessions.create.sql
@@../package_bodies/blog_analytics_api.pkb
@@../../api/modules/admin/module.create.sql

prompt === analytics session context upgrade complete ===
