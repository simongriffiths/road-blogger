create or replace package body blog_analytics_api as
  function clean_varchar(
    p_value in varchar2,
    p_max   in pls_integer
  ) return varchar2 is
  begin
    return substr(trim(p_value), 1, p_max);
  end clean_varchar;

  function json_string(
    p_json in json_object_t,
    p_key  in varchar2,
    p_max  in pls_integer
  ) return varchar2 is
  begin
    if p_json is not null and p_json.has(p_key) then
      return clean_varchar(p_json.get_string(p_key), p_max);
    end if;

    return null;
  exception
    when others then
      return null;
  end json_string;

  function json_number(
    p_json in json_object_t,
    p_key  in varchar2
  ) return number is
  begin
    if p_json is not null and p_json.has(p_key) then
      return p_json.get_number(p_key);
    end if;

    return null;
  exception
    when others then
      return null;
  end json_number;

  function cors_origin(
    p_origin in varchar2
  ) return varchar2 is
    l_origin varchar2(2000) := clean_varchar(p_origin, 2000);
  begin
    if l_origin is not null and app_config_api.is_origin_allowed(l_origin) then
      return l_origin;
    end if;

    return null;
  end cors_origin;

  function first_forwarded_ip(
    p_x_forwarded_for in varchar2
  ) return varchar2 is
    l_value varchar2(1000) := clean_varchar(p_x_forwarded_for, 1000);
    l_comma pls_integer;
  begin
    if l_value is null then
      return null;
    end if;

    l_comma := instr(l_value, ',');
    if l_comma > 0 then
      return clean_varchar(substr(l_value, 1, l_comma - 1), 45);
    end if;

    return clean_varchar(l_value, 45);
  end first_forwarded_ip;

  function first_forwarded_host(
    p_x_forwarded_host in varchar2
  ) return varchar2 is
    l_value varchar2(1000) := clean_varchar(p_x_forwarded_host, 1000);
    l_comma pls_integer;
  begin
    if l_value is null then
      return null;
    end if;

    l_comma := instr(l_value, ',');
    if l_comma > 0 then
      return clean_varchar(substr(l_value, 1, l_comma - 1), 255);
    end if;

    return clean_varchar(l_value, 255);
  end first_forwarded_host;

  function request_ip(
    p_remote_addr      in varchar2,
    p_cf_connecting_ip in varchar2,
    p_x_forwarded_for  in varchar2
  ) return varchar2 is
  begin
    return coalesce(
      clean_varchar(p_cf_connecting_ip, 45),
      first_forwarded_ip(p_x_forwarded_for),
      clean_varchar(p_remote_addr, 45)
    );
  end request_ip;

  procedure record_pageview(
    p_body             in clob,
    p_user_agent       in varchar2,
    p_remote_addr      in varchar2,
    p_cf_connecting_ip in varchar2,
    p_cf_ipcountry     in varchar2,
    p_cf_ray           in varchar2,
    p_x_forwarded_for  in varchar2,
    p_origin           in varchar2,
    p_accept_language  in varchar2,
    p_request_host     in varchar2,
    p_x_forwarded_host in varchar2
  ) is
    pragma autonomous_transaction;
    l_json             json_object_t;
    l_client_event_ts  varchar2(64);
    l_session_id       varchar2(64);
    l_session_started  varchar2(64);
    l_session_page_seq number;
    l_page_path        varchar2(2000);
    l_page_title       varchar2(500);
    l_referrer         varchar2(2000);
    l_language         varchar2(64);
    l_screen_width     number;
    l_screen_height    number;
    l_timezone         varchar2(100);
    l_user_agent       varchar2(1000);
    l_request_ip       varchar2(45);
    l_request_host     varchar2(255);
    l_cf_connecting_ip varchar2(45);
    l_cf_ipcountry     varchar2(2);
    l_cf_ray           varchar2(100);
    l_x_forwarded_for  varchar2(1000);
    l_x_forwarded_host varchar2(255);
    l_origin           varchar2(2000);
  begin
    begin
      l_json := json_object_t.parse(nvl(p_body, '{}'));
    exception
      when others then
        rollback;
        return;
    end;

    l_client_event_ts  := json_string(l_json, 'event_ts', 64);
    l_session_id       := json_string(l_json, 'session_id', 64);
    l_session_started  := json_string(l_json, 'session_started_at', 64);
    l_session_page_seq := json_number(l_json, 'session_page_seq');
    l_page_path        := json_string(l_json, 'path', 2000);
    l_page_title       := json_string(l_json, 'title', 500);
    l_referrer         := json_string(l_json, 'referrer', 2000);
    l_language         := coalesce(json_string(l_json, 'language', 64), clean_varchar(p_accept_language, 64));
    l_screen_width     := json_number(l_json, 'screen_width');
    l_screen_height    := json_number(l_json, 'screen_height');
    l_timezone         := json_string(l_json, 'timezone', 100);
    l_user_agent       := clean_varchar(p_user_agent, 1000);
    l_request_ip       := request_ip(p_remote_addr, p_cf_connecting_ip, p_x_forwarded_for);
    l_request_host     := clean_varchar(p_request_host, 255);
    l_cf_connecting_ip := clean_varchar(p_cf_connecting_ip, 45);
    l_cf_ipcountry     := upper(clean_varchar(p_cf_ipcountry, 2));
    l_cf_ray           := clean_varchar(p_cf_ray, 100);
    l_x_forwarded_for  := clean_varchar(p_x_forwarded_for, 1000);
    l_x_forwarded_host := first_forwarded_host(p_x_forwarded_host);
    l_origin           := clean_varchar(p_origin, 2000);

    insert into analytics_events (
      client_event_ts,
      session_id,
      session_started_at,
      session_page_seq,
      page_path,
      page_title,
      referrer,
      language,
      screen_width,
      screen_height,
      timezone,
      user_agent,
      request_ip,
      request_host,
      cf_connecting_ip,
      cf_ipcountry,
      cf_ray,
      x_forwarded_for,
      x_forwarded_host,
      origin
    ) values (
      l_client_event_ts,
      l_session_id,
      l_session_started,
      l_session_page_seq,
      l_page_path,
      l_page_title,
      l_referrer,
      l_language,
      l_screen_width,
      l_screen_height,
      l_timezone,
      l_user_agent,
      l_request_ip,
      l_request_host,
      l_cf_connecting_ip,
      l_cf_ipcountry,
      l_cf_ray,
      l_x_forwarded_for,
      l_x_forwarded_host,
      l_origin
    );

    commit;
  exception
    when others then
      rollback;
  end record_pageview;
end blog_analytics_api;
/
