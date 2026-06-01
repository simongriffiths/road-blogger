create table app_config (
  config_key    varchar2(128 char) not null,
  config_value  clob,
  updated_at    timestamp with time zone default systimestamp not null,
  constraint app_config_pk primary key (config_key),
  constraint app_config_key_chk check (config_key = upper(trim(config_key)))
)
lob (config_value) store as securefile (
  cache reads
);

comment on table app_config is 'Schema-local application configuration for one ROAD Blogger site.';
comment on column app_config.config_key is 'Uppercase configuration key.';
comment on column app_config.config_value is 'Configuration value stored as CLOB to allow JSON lists, longer URLs, and optional unset values.';
comment on column app_config.updated_at is 'Last update timestamp.';
