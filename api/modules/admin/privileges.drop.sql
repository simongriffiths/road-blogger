whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

-- INTENT:
-- Purpose: Remove the ORDS privileges protecting the admin endpoints.
-- Approach: Delete blog.api, and admin.privilege in case a schema predates the phase 1 rename.
-- Reason: Teardown counterpart to privileges.create.sql.
-- Expected objects:
--   ORDS privileges blog.api and admin.privilege removed
-- Risk: High if run against a live environment -- it leaves the admin endpoints UNPROTECTED rather
--   than merely unreachable. Deleting a privilege does not delete the module it guarded.
-- Prior history checked: no prior privilege teardown exists for this project.
-- END INTENT

begin
  ords.delete_privilege(p_name => 'blog.api');
exception
  when others then
    dbms_output.put_line('Note: privilege blog.api may not exist - ' || sqlerrm);
end;
/

begin
  ords.delete_privilege(p_name => 'admin.privilege');
exception
  when others then
    dbms_output.put_line('Note: privilege admin.privilege may not exist - ' || sqlerrm);
end;
/

commit;
