whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === drop package specs ===
begin
  execute immediate 'drop package road_deploy_api';
exception
  when others then
    if sqlcode != -4043 then
      raise;
    end if;
end;
/

begin
  for p in (
    select object_name
     from user_objects
     where object_type = 'PACKAGE'
       and object_name in ('ROAD_ADMIN_API_TEST', 'ROAD_ADMIN_API', 'SESSION_API', 'ROAD_CTX_PKG_TEST', 'ROAD_CTX_PKG', 'ERROR_API_TEST', 'ERROR_API', 'SUB_GDPR', 'SUB_NEWSLETTER', 'SUB_EMAIL', 'SUB_API', 'SITE_SEARCH_API', 'BLOG_ANALYTICS_API', 'UI_ASSETS_API', 'ADMIN_STATUS_API', 'APP_CONFIG_API')
  ) loop
    execute immediate 'drop package ' || dbms_assert.simple_sql_name(p.object_name);
  end loop;
end;
/
