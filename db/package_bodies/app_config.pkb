create or replace package body app_config_api as
  function normalise_key(
    p_key in varchar2
  ) return varchar2
  as
  begin
    return upper(trim(p_key));
  end normalise_key;

  procedure set_value(
    p_key   in varchar2,
    p_value in clob
  ) as
    l_key app_config.config_key%type := normalise_key(p_key);
  begin
    if l_key is null then
      raise_application_error(-20000, 'Configuration key is required.');
    end if;

    update app_config
       set config_value = p_value,
           updated_at = systimestamp
     where config_key = l_key;

    if sql%rowcount = 0 then
      insert into app_config (
        config_key,
        config_value,
        updated_at
      ) values (
        l_key,
        p_value,
        systimestamp
      );
    end if;
  end set_value;

  function get_clob(
    p_key in varchar2
  ) return clob
  as
    l_key   app_config.config_key%type := normalise_key(p_key);
    l_value app_config.config_value%type;
  begin
    select config_value
      into l_value
      from app_config
     where config_key = l_key;

    return l_value;
  exception
    when no_data_found then
      return null;
  end get_clob;

  function get_value(
    p_key in varchar2
  ) return varchar2
  as
    l_value clob;
  begin
    l_value := get_clob(p_key);

    if l_value is null then
      return null;
    end if;

    return dbms_lob.substr(l_value, 32767, 1);
  end get_value;

  function get_required_value(
    p_key in varchar2
  ) return varchar2
  as
    l_value varchar2(32767);
  begin
    l_value := get_value(p_key);

    if l_value is null then
      raise_application_error(-20001, 'Missing required configuration key: ' || normalise_key(p_key));
    end if;

    return l_value;
  end get_required_value;

  function is_origin_allowed(
    p_origin in varchar2
  ) return boolean
  as
    l_origin  varchar2(4000) := trim(p_origin);
    l_json    clob;
    l_origins json_array_t;
  begin
    if l_origin is null then
      return false;
    end if;

    l_json := get_clob('ALLOWED_ORIGINS');

    if l_json is null then
      return false;
    end if;

    l_origins := json_array_t.parse(l_json);

    for i in 0 .. l_origins.get_size - 1 loop
      if l_origins.get_string(i) = l_origin then
        return true;
      end if;
    end loop;

    return false;
  exception
    when others then
      return false;
  end is_origin_allowed;
end app_config_api;
/
