whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === drop tables ===
begin
  for t in (
    select table_name
      from user_tables
     where table_name in (
       'CLICK_EVENTS',
       'OPEN_EVENTS',
       'LINK_REGISTRY',
       'SEND_RECIPIENTS',
       'NEWSLETTER_SENDS',
       'EMAIL_QUEUE',
       'RATE_LIMIT_LOG',
       'SUPPRESSION_LIST',
       'SUBSCRIBERS',
       'SITE_PAGE_CHUNKS',
       'SITE_PAGES',
       'SITE_SEARCH_IMPORT_RUNS',
       'ANALYTICS_EVENTS',
       'UI_ASSETS',
       'APP_CONFIG',
       'ROAD_PRINCIPAL_ROLES',
       'ROAD_ROLE_PERMISSIONS',
       'ROAD_PERMISSIONS',
       'ROAD_ROLES',
       'ROAD_PRINCIPALS',
       'ROAD_CONFIG',
       'ERROR_LOG'
     )
     order by case table_name
       when 'CLICK_EVENTS' then 1
       when 'OPEN_EVENTS' then 2
       when 'LINK_REGISTRY' then 3
       when 'SEND_RECIPIENTS' then 4
       when 'NEWSLETTER_SENDS' then 5
       when 'EMAIL_QUEUE' then 6
       when 'RATE_LIMIT_LOG' then 7
       when 'SUPPRESSION_LIST' then 8
       when 'SUBSCRIBERS' then 9
       when 'SITE_PAGE_CHUNKS' then 10
       when 'SITE_PAGES' then 11
       when 'SITE_SEARCH_IMPORT_RUNS' then 12
       when 'ANALYTICS_EVENTS' then 13
       when 'UI_ASSETS' then 14
       when 'APP_CONFIG' then 15
       when 'ROAD_PRINCIPAL_ROLES' then 16
       when 'ROAD_ROLE_PERMISSIONS' then 17
       when 'ROAD_PERMISSIONS' then 18
       when 'ROAD_ROLES' then 19
       when 'ROAD_PRINCIPALS' then 20
       when 'ROAD_CONFIG' then 21
       when 'ERROR_LOG' then 22
     end
  ) loop
    execute immediate 'drop table ' || dbms_assert.simple_sql_name(t.table_name) || ' cascade constraints purge';
  end loop;
end;
/
@db/tables/road_deploy_tokens.drop.sql
