-- ============================================================
-- OCI Email Delivery ADMIN Pre-requisites
-- Run as ADMIN before the application schema can send email.
--
-- This script only grants network access. Run
-- db/setup/configure_email_delivery.sql as the application schema afterwards
-- to create the schema-owned SMTP credential and app configuration.
--
-- Values are loaded from:
--   /Users/Simon/config/road_blogger_email_setup.sql
--
-- OCI Console pre-requisites (manual, outside this script):
--   a. OCI Email Delivery service enabled in tenancy home region
--   b. Approved sender address configured
--      e.g. newsletter@yourdomain.com
--   c. SPF and DKIM DNS records added to sending domain
--   d. SMTP credentials generated for an OCI IAM user:
--      OCI Console → Identity → Users → [user] → SMTP Credentials
--      Note the username (looks like: ocid1.user.oc1...) and password
--   e. OCI SMTP endpoint for your region, e.g.:
--      smtp.email.eu-frankfurt-1.oci.oraclecloud.com  (Frankfurt)
--      smtp.email.uk-london-1.oci.oraclecloud.com     (London)
--      smtp.email.us-ashburn-1.oci.oraclecloud.com    (Ashburn)
--      Port: 587 (STARTTLS)
-- ============================================================

-- INTENT:
-- Purpose: Grant OCI Email Delivery network access for the ROAD Blogger application schema.
-- Approach: Source local SQLcl definitions and append a DBMS_NETWORK_ACL_ADMIN host ACE as ADMIN.
-- Reason: UTL_SMTP cannot reach OCI SMTP until the application schema has host/port ACL privileges.
-- Expected objects:
--   Network ACL host ACE for configured SMTP host and schema user
-- Risk: High
-- Prior history checked: Email delivery setup and email queue runs were reviewed in db-history.
-- END INTENT

set verify off
set define ^

@/Users/Simon/config/road_blogger_email_setup.sql

BEGIN
    DBMS_NETWORK_ACL_ADMIN.APPEND_HOST_ACE(
        host       => q'~^road_blogger_smtp_host~',
        lower_port => TO_NUMBER(q'~^road_blogger_smtp_port~'),
        upper_port => TO_NUMBER(q'~^road_blogger_smtp_port~'),
        ace        => xs$ace_type(
                          privilege_list => xs$name_list('smtp'),
                          principal_name => UPPER(q'~^road_blogger_schema_user~'),
                          principal_type => xs_acl.ptype_db
                      )
    );
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('ACL granted to ^road_blogger_schema_user for ^road_blogger_smtp_host:^road_blogger_smtp_port');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -24243 THEN
            DBMS_OUTPUT.PUT_LINE('ACL already exists for ^road_blogger_schema_user on ^road_blogger_smtp_host:^road_blogger_smtp_port');
        ELSE
            RAISE;
        END IF;
END;
/

set define &
