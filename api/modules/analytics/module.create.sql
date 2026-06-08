-- ============================================================
-- ORDS Analytics Module
-- Public, unauthenticated, append-only pageview collection.
-- Schema ORDS enablement and URL mapping are handled by admin/bootstrap scripts.
-- ============================================================

begin
  ords.delete_module(p_module_name => 'analytics');
exception
  when others then
    null;
end;
/

begin
  ords.define_module(
    p_module_name    => 'analytics',
    p_base_path      => '/analytics/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'Public page analytics collection endpoint'
  );
end;
/

begin
  ords.define_template(
    p_module_name => 'analytics',
    p_pattern     => 'pageview',
    p_comments    => 'Collects public pageview analytics events'
  );

  ords.define_handler(
    p_module_name   => 'analytics',
    p_pattern       => 'pageview',
    p_method        => 'POST',
    p_source_type   => ords.source_type_plsql,
    p_mimes_allowed => 'application/json,text/plain',
    p_source        => q'[
declare
  l_origin  varchar2(2000) := :origin;
  l_allowed varchar2(2000) := blog_analytics_api.cors_origin(l_origin);
begin
  if l_origin is not null and l_allowed is null then
    owa_util.status_line(403, 'Forbidden', false);
    owa_util.mime_header('text/plain', false);
    htp.p('Cache-Control: no-store');
    htp.p('Vary: Origin');
    owa_util.http_header_close();
    return;
  end if;

  blog_analytics_api.record_pageview(
    p_body             => :body_text,
    p_user_agent       => :user_agent,
    p_remote_addr      => owa_util.get_cgi_env('REMOTE_ADDR'),
    p_cf_connecting_ip => :cf_connecting_ip,
    p_cf_ipcountry     => :cf_ipcountry,
    p_cf_ray           => :cf_ray,
    p_x_forwarded_for  => :x_forwarded_for,
    p_origin           => l_origin,
    p_accept_language  => :accept_language,
    p_request_host     => owa_util.get_cgi_env('HTTP_HOST'),
    p_x_forwarded_host => owa_util.get_cgi_env('HTTP_X_FORWARDED_HOST')
  );

  owa_util.status_line(204, 'No Content', false);
  owa_util.mime_header('text/plain', false);
  if l_allowed is not null then
    htp.p('Access-Control-Allow-Origin: ' || l_allowed);
  end if;
  htp.p('Cache-Control: no-store');
  htp.p('Vary: Origin');
  owa_util.http_header_close();
exception
  when others then
    owa_util.status_line(204, 'No Content', false);
    owa_util.mime_header('text/plain', false);
    htp.p('Cache-Control: no-store');
    htp.p('Vary: Origin');
    owa_util.http_header_close();
end;
    ]',
    p_comments      => 'Records one best-effort public pageview event and returns 204'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'Origin',
    p_bind_variable_name => 'origin',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'User-Agent',
    p_bind_variable_name => 'user_agent',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'CF-Connecting-IP',
    p_bind_variable_name => 'cf_connecting_ip',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'CF-IPCountry',
    p_bind_variable_name => 'cf_ipcountry',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'CF-Ray',
    p_bind_variable_name => 'cf_ray',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'X-Forwarded-For',
    p_bind_variable_name => 'x_forwarded_for',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  ords.define_parameter(
    p_module_name        => 'analytics',
    p_pattern            => 'pageview',
    p_method             => 'POST',
    p_name               => 'Accept-Language',
    p_bind_variable_name => 'accept_language',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN'
  );

  commit;
end;
/
