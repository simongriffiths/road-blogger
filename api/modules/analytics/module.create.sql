-- ============================================================
-- ORDS Analytics Module
-- Public, unauthenticated, append-only pageview collection.
-- ============================================================

begin
  ords.enable_schema(
    p_enabled             => true,
    p_schema              => user,
    p_url_mapping_type    => 'BASE_PATH',
    p_url_mapping_pattern => 'blog',
    p_auto_rest_auth      => false
  );
exception
  when others then
    null;
end;
/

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
  l_origin  varchar2(2000) := owa_util.get_cgi_env('HTTP_ORIGIN');
  l_allowed varchar2(2000) := blog_analytics.cors_origin(l_origin);
begin
  if l_origin is not null and l_allowed is null then
    owa_util.status_line(403, 'Forbidden', false);
    owa_util.mime_header('text/plain', false);
    htp.p('Cache-Control: no-store');
    htp.p('Vary: Origin');
    owa_util.http_header_close();
    return;
  end if;

  blog_analytics.record_pageview(
    p_body             => :body_text,
    p_user_agent       => owa_util.get_cgi_env('HTTP_USER_AGENT'),
    p_remote_addr      => owa_util.get_cgi_env('REMOTE_ADDR'),
    p_cf_connecting_ip => owa_util.get_cgi_env('HTTP_CF_CONNECTING_IP'),
    p_cf_ipcountry     => owa_util.get_cgi_env('HTTP_CF_IPCOUNTRY'),
    p_cf_ray           => owa_util.get_cgi_env('HTTP_CF_RAY'),
    p_x_forwarded_for  => owa_util.get_cgi_env('HTTP_X_FORWARDED_FOR'),
    p_origin           => l_origin,
    p_accept_language  => owa_util.get_cgi_env('HTTP_ACCEPT_LANGUAGE')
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

  commit;
end;
/
