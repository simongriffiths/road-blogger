whenever oserror exit failure rollback
whenever sqlerror exit sql.sqlcode rollback

prompt === deploy seed data ===
@db/config/app_config.seed.dev.sql
