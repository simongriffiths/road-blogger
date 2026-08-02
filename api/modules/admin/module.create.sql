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

-- INTENT:
-- Purpose: Recreate protected admin ORDS endpoints with range-aware analytics reports.
-- Approach: Keep existing endpoint names and add optional days, source_context, and limit query binds to analytics report SQL.
-- Reason: Let the admin UI report top pages, referrers, countries, and sessions for a chosen date range without adding new tables.
-- Expected objects:
--   admin ORDS module
--   admin.privilege
-- Risk: Low
-- Prior history checked: Admin/status, analytics, ORDS 90_rest, and ORDS_HANDLERS_MD_CK history reviewed in db-history.
-- END INTENT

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
            with params as (
              select case
                       when regexp_like(:days, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:days), 1), 3660)
                     end as days,
                     nullif(:source_context, '') as source_context
                from dual
            ),
            filtered_events as (
              select trunc(cast(e.event_ts at time zone 'UTC' as timestamp)) as view_date_utc
                from analytics_events e
               cross join params p
               where (
                       p.days is null
                       or cast(e.event_ts at time zone 'UTC' as timestamp) >=
                       trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - (p.days - 1)
                     )
                 and (
                       p.source_context is null
                       or coalesce(
                            nullif(e.origin, ''),
                            nullif(e.x_forwarded_host, ''),
                            nullif(e.request_host, ''),
                            '(unknown)'
                       ) = p.source_context
                     )
            )
            select to_char(view_date_utc, 'YYYY-MM-DD') as view_date_utc,
                   count(*) as view_count
              from filtered_events
             group by view_date_utc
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
            with params as (
              select case
                       when regexp_like(:days, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:days), 1), 3660)
                     end as days,
                     case
                       when regexp_like(:limit, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:limit), 1), 500)
                       else 100
                     end as row_limit,
                     nullif(:source_context, '') as source_context
                from dual
            ),
            filtered as (
              select e.page_path,
                     e.page_title,
                     e.event_ts,
                     coalesce(
                       nullif(e.origin, ''),
                       nullif(e.x_forwarded_host, ''),
                       nullif(e.request_host, ''),
                       '(unknown)'
                     ) as source_context
                from analytics_events e
               cross join params p
               where e.page_path is not null
                 and (
                       p.days is null
                    or cast(e.event_ts at time zone 'UTC' as timestamp) >=
                       trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - (p.days - 1)
                 )
                 and (
                       p.source_context is null
                    or coalesce(
                         nullif(e.origin, ''),
                         nullif(e.x_forwarded_host, ''),
                         nullif(e.request_host, ''),
                         '(unknown)'
                       ) = p.source_context
                 )
            ),
            aggregated as (
              select page_path,
                     max(page_title) keep (dense_rank last order by event_ts) as latest_title,
                     count(*) as view_count,
                     max(event_ts) as last_view_ts
                from filtered
               group by page_path
            ),
            ranked as (
              select a.*,
                     row_number() over (order by view_count desc, page_path) as rn
                from aggregated a
            )
            select r.page_path,
                   r.latest_title,
                   r.view_count,
                   to_char(r.last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from ranked r
             cross join params p
             where r.rn <= p.row_limit
             order by r.rn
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
            with params as (
              select case
                       when regexp_like(:days, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:days), 1), 3660)
                     end as days,
                     case
                       when regexp_like(:limit, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:limit), 1), 500)
                       else 200
                     end as row_limit,
                     nullif(:source_context, '') as source_context
                from dual
            ),
            filtered as (
              select coalesce(
                       nullif(e.origin, ''),
                       nullif(e.x_forwarded_host, ''),
                       nullif(e.request_host, ''),
                       '(unknown)'
                     ) as source_context,
                     e.page_path,
                     e.page_title,
                     e.event_ts
                from analytics_events e
               cross join params p
               where e.page_path is not null
                 and (
                       p.days is null
                    or cast(e.event_ts at time zone 'UTC' as timestamp) >=
                       trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - (p.days - 1)
                 )
                 and (
                       p.source_context is null
                    or coalesce(
                         nullif(e.origin, ''),
                         nullif(e.x_forwarded_host, ''),
                         nullif(e.request_host, ''),
                         '(unknown)'
                       ) = p.source_context
                 )
            ),
            aggregated as (
              select source_context,
                     page_path,
                     max(page_title) keep (dense_rank last order by event_ts) as latest_title,
                     count(*) as view_count,
                     max(event_ts) as last_view_ts
                from filtered
               group by source_context, page_path
            ),
            ranked as (
              select a.*,
                     row_number() over (order by view_count desc, source_context, page_path) as rn
                from aggregated a
            )
            select r.source_context,
                   r.page_path,
                   r.latest_title,
                   r.view_count,
                   to_char(r.last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from ranked r
             cross join params p
             where r.rn <= p.row_limit
             order by r.rn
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
            with params as (
              select case
                       when regexp_like(:days, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:days), 1), 3660)
                     end as days,
                     case
                       when regexp_like(:limit, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:limit), 1), 500)
                       else 200
                     end as row_limit,
                     nullif(:source_context, '') as source_context
                from dual
            ),
            filtered as (
              select coalesce(
                       nullif(e.origin, ''),
                       nullif(e.x_forwarded_host, ''),
                       nullif(e.request_host, ''),
                       '(unknown)'
                     ) as source_context,
                     e.session_id,
                     e.session_started_at,
                     e.page_path,
                     e.event_ts,
                     e.session_page_seq
                from analytics_events e
               cross join params p
               where e.session_id is not null
                 and (
                       p.days is null
                    or cast(e.event_ts at time zone 'UTC' as timestamp) >=
                       trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - (p.days - 1)
                 )
                 and (
                       p.source_context is null
                    or coalesce(
                         nullif(e.origin, ''),
                         nullif(e.x_forwarded_host, ''),
                         nullif(e.request_host, ''),
                         '(unknown)'
                       ) = p.source_context
                 )
            ),
            aggregated as (
              select source_context,
                     session_id,
                     min(session_started_at) as session_started_at,
                     count(*) as pageview_count,
                     count(distinct page_path) as distinct_page_count,
                     min(event_ts) as first_event_ts,
                     max(event_ts) as last_event_ts,
                     max(session_page_seq) as max_session_page_seq
                from filtered
               group by source_context, session_id
            ),
            ranked as (
              select a.*,
                     row_number() over (order by last_event_ts desc, source_context, session_id) as rn
                from aggregated a
            )
            select r.source_context,
                   r.session_id,
                   r.session_started_at,
                   r.pageview_count,
                   r.distinct_page_count,
                   r.max_session_page_seq,
                   to_char(r.first_event_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as first_event_ts_utc,
                   to_char(r.last_event_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_event_ts_utc
              from ranked r
             cross join params p
             where r.rn <= p.row_limit
             order by r.rn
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
            with params as (
              select case
                       when regexp_like(:days, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:days), 1), 3660)
                     end as days,
                     case
                       when regexp_like(:limit, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:limit), 1), 500)
                       else 100
                     end as row_limit,
                     nullif(:source_context, '') as source_context
                from dual
            ),
            filtered as (
              select nvl(nullif(e.referrer, ''), '(direct)') as referrer,
                     e.event_ts,
                     coalesce(
                       nullif(e.origin, ''),
                       nullif(e.x_forwarded_host, ''),
                       nullif(e.request_host, ''),
                       '(unknown)'
                     ) as source_context
                from analytics_events e
               cross join params p
               where (
                       p.days is null
                    or cast(e.event_ts at time zone 'UTC' as timestamp) >=
                       trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - (p.days - 1)
                 )
                 and (
                       p.source_context is null
                    or coalesce(
                         nullif(e.origin, ''),
                         nullif(e.x_forwarded_host, ''),
                         nullif(e.request_host, ''),
                         '(unknown)'
                       ) = p.source_context
                 )
            ),
            aggregated as (
              select referrer,
                     count(*) as view_count,
                     max(event_ts) as last_view_ts
                from filtered
               group by referrer
            ),
            ranked as (
              select a.*,
                     row_number() over (order by view_count desc, referrer) as rn
                from aggregated a
            )
            select r.referrer,
                   r.view_count,
                   to_char(r.last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from ranked r
             cross join params p
             where r.rn <= p.row_limit
             order by r.rn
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
            with params as (
              select case
                       when regexp_like(:days, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:days), 1), 3660)
                     end as days,
                     case
                       when regexp_like(:limit, '^[[:digit:]]{1,4}$')
                       then least(greatest(to_number(:limit), 1), 500)
                       else 100
                     end as row_limit,
                     nullif(:source_context, '') as source_context
                from dual
            ),
            filtered as (
              select nvl(nullif(e.cf_ipcountry, ''), 'XX') as country_code,
                     e.event_ts,
                     coalesce(
                       nullif(e.origin, ''),
                       nullif(e.x_forwarded_host, ''),
                       nullif(e.request_host, ''),
                       '(unknown)'
                     ) as source_context
                from analytics_events e
               cross join params p
               where (
                       p.days is null
                    or cast(e.event_ts at time zone 'UTC' as timestamp) >=
                       trunc(cast(systimestamp at time zone 'UTC' as timestamp)) - (p.days - 1)
                 )
                 and (
                       p.source_context is null
                    or coalesce(
                         nullif(e.origin, ''),
                         nullif(e.x_forwarded_host, ''),
                         nullif(e.request_host, ''),
                         '(unknown)'
                       ) = p.source_context
                 )
            ),
            aggregated as (
              select country_code,
                     count(*) as view_count,
                     max(event_ts) as last_view_ts
                from filtered
               group by country_code
            ),
            ranked as (
              select a.*,
                     row_number() over (order by view_count desc, country_code) as rn
                from aggregated a
            )
            select r.country_code,
                   r.view_count,
                   to_char(r.last_view_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') as last_view_ts_utc
              from ranked r
             cross join params p
             where r.rn <= p.row_limit
             order by r.rn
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
