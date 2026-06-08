create or replace package blog_analytics_api as
  function cors_origin(
    p_origin in varchar2
  ) return varchar2;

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
    p_request_host     in varchar2 default null,
    p_x_forwarded_host in varchar2 default null
  );
end blog_analytics_api;
/
