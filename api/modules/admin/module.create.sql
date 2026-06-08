-- ============================================================
-- ORDS Admin Module — GDPR Endpoints
-- Protected — requires ORDS First Party Auth.
-- Base path: /admin/
-- Schema ORDS enablement and URL mapping are handled by admin/bootstrap scripts.
--
-- Endpoints:
--   POST /admin/gdpr/erase        — right to erasure
--   GET  /admin/gdpr/consent      — consent audit record
--   GET  /admin/gdpr/export       — data portability export
-- ============================================================

BEGIN
    ORDS.DELETE_MODULE(p_module_name => 'admin');
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

-- Create or extend the admin module
BEGIN
    -- Admin module may already exist from M5 — use DEFINE which is idempotent
    BEGIN
        ORDS.DEFINE_MODULE(
            p_module_name    => 'admin',
            p_base_path      => '/admin/',
            p_items_per_page => 0,
            p_status         => 'PUBLISHED',
            p_comments       => 'Protected admin endpoints. Requires ORDS First Party Auth.'
        );
    EXCEPTION
        WHEN OTHERS THEN NULL;  -- Module already exists
    END;
END;
/

-- ------------------------------------------------------------
-- Privilege: protect all /admin/ endpoints
-- ------------------------------------------------------------
DECLARE
    l_roles    OWA.VC_ARR;
    l_patterns OWA.VC_ARR;
    l_modules  OWA.VC_ARR;
BEGIN
    l_roles(1)    := 'SQL Developer';   -- ORDS built-in role
    l_patterns(1) := '/admin/*';

    ORDS.DEFINE_PRIVILEGE(
        p_privilege_name => 'admin.privilege',
        p_roles          => l_roles,
        p_patterns       => l_patterns,
        p_modules        => l_modules,
        p_label          => 'Admin',
        p_description    => 'Access to admin endpoints',
        p_comments       => NULL
    );
END;
/

-- ------------------------------------------------------------
-- POST /admin/gdpr/erase
-- Body: {"email": "address@example.com"}
-- Returns: {"status": "ok|not_found|error", "message": "..."}
-- ------------------------------------------------------------
BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'gdpr/erase'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name   => 'admin',
        p_pattern       => 'gdpr/erase',
        p_method        => 'POST',
        p_source_type   => ORDS.SOURCE_TYPE_PLSQL,
        p_mimes_allowed => 'application/json',
        p_source        => '
DECLARE
    l_body    CLOB   := :body_text;
    l_json    JSON_OBJECT_T;
    l_email   VARCHAR2(320);
    l_status  VARCHAR2(50);
    l_message VARCHAR2(500);
BEGIN
    l_json  := JSON_OBJECT_T.PARSE(l_body);
    l_email := l_json.get_string(''email'');

    IF l_email IS NULL THEN
        HTP.p(JSON_OBJECT(''status'' VALUE ''error'',
                          ''message'' VALUE ''email is required''));
        :status_code := 400;
        RETURN;
    END IF;

    sub_gdpr.erase_subscriber(
        p_email   => l_email,
        p_status  => l_status,
        p_message => l_message
    );

    HTP.p(JSON_OBJECT(
        ''status''  VALUE l_status,
        ''message'' VALUE l_message
    ));

    :status_code := CASE l_status
        WHEN ''ok''        THEN 200
        WHEN ''not_found'' THEN 404
        ELSE                    500
    END;
END;
        '
    );
END;
/

-- ------------------------------------------------------------
-- GET /admin/gdpr/consent?email=address@example.com
-- Returns JSON consent audit record.
-- ------------------------------------------------------------
BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'gdpr/consent'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name  => 'admin',
        p_pattern      => 'gdpr/consent',
        p_method       => 'GET',
        p_source_type  => ORDS.SOURCE_TYPE_PLSQL,
        p_source       => '
DECLARE
    l_email  VARCHAR2(320) := :email;
    l_result CLOB;
BEGIN
    IF l_email IS NULL THEN
        HTP.p(JSON_OBJECT(''error'' VALUE ''email parameter required''));
        :status_code := 400;
        RETURN;
    END IF;

    l_result := sub_gdpr.get_consent_record(l_email);
    HTP.p(l_result);
    :status_code := 200;
END;
        '
    );
END;
/

-- ------------------------------------------------------------
-- GET /admin/gdpr/export?email=address@example.com
-- Returns JSON data portability export.
-- ------------------------------------------------------------
BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'gdpr/export'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name  => 'admin',
        p_pattern      => 'gdpr/export',
        p_method       => 'GET',
        p_source_type  => ORDS.SOURCE_TYPE_PLSQL,
        p_source       => '
DECLARE
    l_email  VARCHAR2(320) := :email;
    l_result CLOB;
BEGIN
    IF l_email IS NULL THEN
        HTP.p(JSON_OBJECT(''error'' VALUE ''email parameter required''));
        :status_code := 400;
        RETURN;
    END IF;

    l_result := sub_gdpr.export_subscriber_data(l_email);
    HTP.p(l_result);
    :status_code := 200;
END;
        '
    );
END;
/

-- ------------------------------------------------------------
-- Reporting endpoints
-- Return ORDS collection JSON over schema-local reporting views.
-- ------------------------------------------------------------
BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'status'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'status',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_PLSQL,
        p_source      => q'[
DECLARE
    l_result CLOB;
BEGIN
    l_result := admin_status_api.status_json;

    OWA_UTIL.status_line(200, 'OK', FALSE);
    OWA_UTIL.mime_header('application/json', FALSE);
    HTP.p('Cache-Control: no-store');
    OWA_UTIL.http_header_close();
    HTP.prn(l_result);
END;
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/daily'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/daily',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select to_char(view_date_utc, 'YYYY-MM-DD') as view_date_utc,
                   view_count
              from v_analytics_daily_views
             order by view_date_utc desc
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/search/status'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/search/status',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select status,
                   page_count,
                   chunk_count,
                   embedded_chunk_count,
                   to_char(oldest_indexed_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as oldest_indexed_at_utc,
                   to_char(newest_indexed_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as newest_indexed_at_utc
              from v_search_index_status
             order by status
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/top-pages'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/top-pages',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select page_path,
                   latest_title,
                   view_count,
                   to_char(last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from v_analytics_top_pages
             order by view_count desc, page_path
             fetch first 100 rows only
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/source-pages'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/source-pages',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select source_context,
                   page_path,
                   latest_title,
                   view_count,
                   to_char(last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from v_analytics_source_pages
             order by view_count desc, source_context, page_path
             fetch first 200 rows only
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/sessions'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/sessions',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select source_context,
                   session_id,
                   session_started_at,
                   pageview_count,
                   distinct_page_count,
                   max_session_page_seq,
                   to_char(first_event_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as first_event_ts_utc,
                   to_char(last_event_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_event_ts_utc
              from v_analytics_sessions
             order by last_event_ts desc
             fetch first 200 rows only
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/referrers'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/referrers',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select referrer,
                   view_count,
                   to_char(last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from v_analytics_referrers
             order by view_count desc, referrer
             fetch first 100 rows only
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/countries'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/analytics/countries',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select country_code,
                   view_count,
                   to_char(last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from v_analytics_countries
             order by view_count desc, country_code
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/email-queue/summary'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/email-queue/summary',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select email_type,
                   status,
                   row_count,
                   to_char(next_attempt_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as next_attempt_ts_utc,
                   to_char(last_updated_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_updated_ts_utc
              from v_email_queue_summary
             order by email_type, status
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/subscribers/summary'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/subscribers/summary',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select status,
                   count(*) as subscriber_count
              from subscribers
             group by status
             order by status
        ]'
    );
END;
/

BEGIN
    ORDS.DEFINE_TEMPLATE(
        p_module_name => 'admin',
        p_pattern     => 'reports/subscribers/growth'
    );

    ORDS.DEFINE_HANDLER(
        p_module_name => 'admin',
        p_pattern     => 'reports/subscribers/growth',
        p_method      => 'GET',
        p_source_type => ORDS.SOURCE_TYPE_COLLECTION_FEED,
        p_source      => q'[
            select send_id,
                   subject,
                   to_char(send_date, 'YYYY-MM-DD') as send_date,
                   active_subscribers
              from v_subscriber_growth
             order by send_date desc, send_id desc
        ]'
    );
END;
/

COMMIT;
PROMPT GDPR admin endpoints published.
