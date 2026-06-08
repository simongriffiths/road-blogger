# Email Delivery Setup

## Purpose

ROAD Blogger sends subscription confirmation emails through OCI Email Delivery.

The current implementation uses the SMTP submission path from PL/SQL with `UTL_SMTP`. OCI also offers an HTTPS submission API, but that is a different interface and is not what `SUB_EMAIL` currently uses.

## What You Need From OCI

Use the OCI Console in the same region you intend to send from.

### 1. SMTP Endpoint

In OCI Console:

```text
Developer Services
  -> Application Integration
  -> Email Delivery
  -> Configuration
```

Use the **SMTP** sending information, not the HTTPS sending information.

For this code path, the host normally looks like:

```text
smtp.email.<region>.oci.oraclecloud.com
```

For example:

```text
smtp.email.uk-cardiff-1.oci.oraclecloud.com
```

Use the SMTP port shown by the Console. For STARTTLS this is commonly:

```text
587
```

Do not use a host like this for the SMTP setup:

```text
scell0.submit.email.<region>.oci.oraclecloud.com
```

That is the HTTPS submission/API endpoint. It uses a REST API over port `443`, not the SMTP protocol. If you copy that endpoint into `SMTP_HOST`, `UTL_SMTP` will not be speaking the right protocol.

### 2. Approved Sender

In OCI Console:

```text
Developer Services
  -> Application Integration
  -> Email Delivery
  -> Approved Senders
```

Create the exact `From` address ROAD Blogger will use, for example:

```text
elvira@elvirasjournal.io
```

This address must be approved in the same region as the SMTP endpoint you use. If it is not approved, Email Delivery rejects the message with an error like:

```text
535 Authorization failed: Envelope From address <...> not authorized
```

Configure SPF and DKIM for the sending domain as recommended by OCI. Without proper DNS authentication, mail may send but deliver poorly or land in spam.

### 3. SMTP Credentials

In OCI Console:

```text
Identity & Security
  -> Domains
  -> <your identity domain>
  -> Users
  -> <the sending user>
  -> Resources
  -> SMTP credentials
```

Generate SMTP credentials and copy both values immediately:

- SMTP username
- SMTP password

The password cannot be retrieved again later. If it is lost, generate a new credential.

Prefer a dedicated IAM user for Email Delivery rather than a personal admin user.

## Local Config File

Do not paste the SMTP password into a source-controlled file.

Create a local config file outside the repo:

```bash
mkdir -p /Users/Simon/config
cp config/road_blogger_email_setup.sql /Users/Simon/config/road_blogger_email_setup.sql
```

Edit:

```text
/Users/Simon/config/road_blogger_email_setup.sql
```

Set:

```sql
define road_blogger_schema_user = "ROAD_BLOGGER_FREE_DEV"

define road_blogger_smtp_host = "smtp.email.uk-cardiff-1.oci.oraclecloud.com"
define road_blogger_smtp_port = "587"
define road_blogger_smtp_credential_name = "OCI_SMTP"

define road_blogger_smtp_username = "..."
define road_blogger_smtp_password = "..."

define road_blogger_email_from = "elvira@elvirasjournal.io"
define road_blogger_email_reply_to = "simon.j.griffiths@gmail.com"
define road_blogger_email_from_name = "Blogul Elvirei"
```

The setup scripts use `^` as SQLcl's substitution character, so `&` in the SMTP password will not trigger extra prompts. If a value contains a single quote, write it as two single quotes.

## Database Setup

There are two database contexts.

### 1. ADMIN Network ACL

Run as the ADB admin connection:

```bash
sql -name road_blogger_free_admin @db/setup/oci_email_prereqs.sql
```

This grants the application schema permission to connect to the SMTP host and port from the local config file.

### 2. Application Schema Credential And Config

Run as the ROAD Blogger app schema:

```bash
sql -name road_blogger_free_dev @db/setup/configure_email_delivery.sql
```

This creates or replaces the schema-owned `OCI_SMTP` database credential and stores non-secret settings in `APP_CONFIG`.

The SMTP password is stored only in the database credential. It is not stored in `APP_CONFIG`.

## Validate

Check current config:

```sql
select config_key,
       dbms_lob.substr(config_value, 4000, 1) as config_value
  from app_config
 where config_key in (
       'SMTP_HOST',
       'SMTP_PORT',
       'SMTP_CREDENTIAL_NAME',
       'EMAIL_FROM',
       'EMAIL_REPLY_TO',
       'EMAIL_FROM_NAME',
       'SITE_NAME',
       'PUBLIC_BASE_URL',
       'ORDS_PUBLIC_BASE_URL'
 )
 order by config_key;
```

Retry failed confirmation emails:

```bash
sql -name road_blogger_free_dev @db/setup/retry_failed_confirmation_emails.sql
```

Check queue status:

```sql
select q.email_queue_id,
       s.email,
       q.status,
       q.attempt_count,
       q.last_attempt_ts,
       q.last_error
  from email_queue q
  join subscribers s on s.subscriber_id = q.subscriber_id
 order by q.updated_ts desc
 fetch first 20 rows only;
```

A successful send moves the queue row to:

```text
SENT
```

with `LAST_ERROR` empty.

## Common Mistakes

### Copied HTTPS Endpoint Instead Of SMTP Endpoint

Symptom:

- host contains `submit.email`
- port is `443`
- SMTP send fails or behaves unexpectedly

Fix:

- use the SMTP endpoint from the Email Delivery configuration page
- use the SMTP port, commonly `587` for STARTTLS

### From Address Not Approved

Symptom:

```text
535 Authorization failed: Envelope From address <...> not authorized
```

Fix:

- create the exact `EMAIL_FROM` address as an approved sender
- ensure it is approved in the same OCI region as the SMTP endpoint
- rerun `db/setup/configure_email_delivery.sql`
- retry failed queue rows

### Password Causes Extra SQLcl Prompts

Symptom:

- SQLcl asks unexpected substitution questions
- values appear truncated around `&`

Fix:

- use the external config file flow
- the setup scripts set `define ^`, so `&` is treated as an ordinary character

### Emails Send But Look Wrong

Check these `APP_CONFIG` keys:

```text
SITE_NAME
PUBLIC_BASE_URL
ORDS_PUBLIC_BASE_URL
EMAIL_FROM_NAME
```

`PUBLIC_BASE_URL` should be the public website, such as:

```text
https://elvirasjournal.io
```

`ORDS_PUBLIC_BASE_URL` should remain the ORDS host unless a front door proxies ORDS paths through the public domain.

## When To Consider HTTPS Instead

OCI recommends HTTPS submission for new development because it uses REST-style calls and standard OCI SDK authentication. ROAD Blogger currently uses SMTP from PL/SQL, so switching to HTTPS would require replacing the `UTL_SMTP` implementation in `SUB_EMAIL`.

Until that change is made, use the SMTP endpoint and SMTP credentials.
