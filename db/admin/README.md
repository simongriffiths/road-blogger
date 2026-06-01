# Admin Scripts

These scripts are for admin-capable connections only.

They are intentionally outside `bin/run-sql.sh` because the standard runner is for application-schema deployment through a saved app connection. Admin/bootstrap scripts should be run manually from SQLcl after review.

Target Free ADB admin connection:

```bash
sql -name road_blogger_free_admin @db/admin/free-dev-preflight.sql
sql -name road_blogger_free_admin @db/admin/create-road-blogger-free-dev-user.sql
```

The create script is guarded:

- it fails if the target schema already exists
- it fails if the requested ORDS alias is already used by another schema
- it grants only the application privileges needed for ROAD Blogger development
- it enables ORDS only for the new schema
- it does not delete or alter existing Quorate schemas, modules, privileges, or ORDS metadata

After the schema is created, create a separate SQLcl saved connection for the new app schema. Do not use the admin connection for normal ROAD Blogger deploys.
