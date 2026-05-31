-- ============================================================
-- Blog Analytics Module Contract Test
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF

DECLARE
    l_pass  NUMBER := 0;
    l_fail  NUMBER := 0;

    PROCEDURE assert (
        p_test     IN VARCHAR2,
        p_expected IN VARCHAR2,
        p_actual   IN VARCHAR2
    ) IS
    BEGIN
        IF NVL(p_actual, '<<NULL>>') = p_expected THEN
            DBMS_OUTPUT.PUT_LINE('  PASS: ' || p_test);
            l_pass := l_pass + 1;
        ELSE
            DBMS_OUTPUT.PUT_LINE('  FAIL: ' || p_test);
            DBMS_OUTPUT.PUT_LINE('        Expected: ' || p_expected);
            DBMS_OUTPUT.PUT_LINE('        Actual:   ' || NVL(p_actual, '<<NULL>>'));
            l_fail := l_fail + 1;
        END IF;
    END assert;

BEGIN
    DELETE FROM analytics_events WHERE page_path LIKE '/analytics-test%';
    COMMIT;

    assert(
        'Configured origin is allowed',
        'https://yourdomain.com',
        blog_analytics.cors_origin('https://yourdomain.com')
    );

    assert(
        'Unexpected origin is not allowed',
        'Y',
        CASE WHEN blog_analytics.cors_origin('https://evil.example') IS NULL THEN 'Y' ELSE 'N' END
    );

    blog_analytics.record_pageview(
        p_body             => '{"path":"/analytics-test","title":"Analytics Test","referrer":"https://referrer.example/","language":"en-GB","screen_width":1280,"screen_height":720,"timezone":"Europe/London","event_ts":"2026-01-01T00:00:00.000Z"}',
        p_user_agent       => 'analytics-contract-test',
        p_remote_addr      => '192.0.2.1',
        p_cf_connecting_ip => '198.51.100.1',
        p_cf_ipcountry     => 'gb',
        p_cf_ray           => 'contract-ray',
        p_x_forwarded_for  => '198.51.100.1, 203.0.113.1',
        p_origin           => 'https://yourdomain.com',
        p_accept_language  => 'en-GB,en;q=0.9'
    );

    DECLARE
        l_count NUMBER;
        l_ip    VARCHAR2(45);
        l_cc    VARCHAR2(2);
    BEGIN
        SELECT COUNT(*), MAX(request_ip), MAX(cf_ipcountry)
        INTO   l_count, l_ip, l_cc
        FROM   analytics_events
        WHERE  page_path = '/analytics-test';

        assert('Pageview event inserted', '1', TO_CHAR(l_count));
        assert('Cloudflare IP preferred', '198.51.100.1', l_ip);
        assert('Country normalized uppercase', 'GB', l_cc);
    END;

    DECLARE l_count NUMBER; BEGIN
        SELECT view_count INTO l_count
        FROM   v_analytics_top_pages
        WHERE  page_path = '/analytics-test';
        assert('Top pages view includes test page', '1', TO_CHAR(l_count));
    END;

    DECLARE l_count NUMBER; BEGIN
        SELECT view_count INTO l_count
        FROM   v_analytics_referrers
        WHERE  referrer = 'https://referrer.example/';
        assert('Referrers view includes test referrer', '1', TO_CHAR(l_count));
    END;

    DECLARE l_count NUMBER; BEGIN
        SELECT view_count INTO l_count
        FROM   v_analytics_countries
        WHERE  country_code = 'GB';
        assert('Countries view includes test country', '1', TO_CHAR(l_count));
    END;

    DELETE FROM analytics_events WHERE page_path LIKE '/analytics-test%';
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('============================================================');
    DBMS_OUTPUT.PUT_LINE('ANALYTICS TEST SUMMARY');
    DBMS_OUTPUT.PUT_LINE('  Passed: ' || l_pass);
    DBMS_OUTPUT.PUT_LINE('  Failed: ' || l_fail);
    DBMS_OUTPUT.PUT_LINE('  Total:  ' || (l_pass + l_fail));

    IF l_fail = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  Result: ALL TESTS PASSED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('  Result: FAILURES DETECTED');
        RAISE_APPLICATION_ERROR(-20000, 'Analytics contract test failed');
    END IF;

    DBMS_OUTPUT.PUT_LINE('============================================================');
END;
/
