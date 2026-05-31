whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === drop package bodies ===
begin
  for p in (
    select object_name
     from user_objects
     where object_type = 'PACKAGE BODY'
       and object_name in ('SUB_GDPR', 'SUB_NEWSLETTER', 'SUB_EMAIL', 'SUB_API', 'BLOG_ANALYTICS', 'UI_ASSETS_API')
  ) loop
    execute immediate 'drop package body ' || dbms_assert.simple_sql_name(p.object_name);
  end loop;
end;
/
