-- ROAD Blogger Email Delivery local configuration.
-- Copy this file to:
--   /Users/Simon/config/road_blogger_email_setup.sql
--
-- Keep the copied file outside source control and edit the values there.
-- SQLcl setup scripts source that external file directly.
-- The setup scripts use ^ as the SQLcl substitution character so values can
-- contain normal password characters such as & without causing prompts.
-- If a value contains a single quote, write it as two single quotes.

define road_blogger_schema_user = "ROAD_BLOGGER_FREE_DEV"

define road_blogger_smtp_host = "smtp.email.<region>.oci.oraclecloud.com"
define road_blogger_smtp_port = "587"
define road_blogger_smtp_credential_name = "OCI_SMTP"

define road_blogger_smtp_username = "replace-with-oci-smtp-username"
define road_blogger_smtp_password = "replace-with-oci-smtp-password"

define road_blogger_email_from = "replace-with-approved-sender@example.com"
define road_blogger_email_reply_to = "replace-with-reply-to@example.com"
define road_blogger_email_from_name = "Blogul Elvirei"
