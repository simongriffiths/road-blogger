create or replace package app_config_api as
  procedure set_value(
    p_key   in varchar2,
    p_value in clob
  );

  function get_clob(
    p_key in varchar2
  ) return clob;

  function get_value(
    p_key in varchar2
  ) return varchar2;

  function get_required_value(
    p_key in varchar2
  ) return varchar2;

  function is_origin_allowed(
    p_origin in varchar2
  ) return boolean;
end app_config_api;
/
