-- ============================================================
-- Package: SUB_EMAIL
-- Transactional email only:
--   - Double opt-in confirmation
--   - Unsubscribe acknowledgement
--
-- Bulk newsletter dispatch is in SUB_NEWSLETTER.
-- All email sent via OCI Email Delivery / UTL_SMTP.
-- ============================================================

-- INTENT:
-- Purpose: Define the transactional email package contract.
-- Approach: Expose confirmation, queue processing, retry, and unsubscribe acknowledgement procedures separately from newsletter dispatch.
-- Reason: Subscriber lifecycle email must be testable and schedulable without coupling to bulk newsletter features.
-- Expected objects:
--   SUB_EMAIL package specification
-- Risk: Medium
-- Prior history checked: SUB_EMAIL spec/body and email queue runs were reviewed in db-history.
-- END INTENT

CREATE OR REPLACE PACKAGE sub_email AS

    -- --------------------------------------------------------
    -- Send confirmation email to a new PENDING subscriber.
    -- Called from sub_api.subscribe after INSERT.
    -- --------------------------------------------------------
    PROCEDURE send_confirmation (
        p_subscriber_id IN NUMBER
    );

    -- --------------------------------------------------------
    -- Queue confirmation email for asynchronous delivery.
    -- Called from sub_api.subscribe inside the request transaction.
    -- --------------------------------------------------------
    PROCEDURE enqueue_confirmation (
        p_subscriber_id IN NUMBER
    );

    -- --------------------------------------------------------
    -- Process due transactional email queue rows.
    -- Intended for DBMS_SCHEDULER.
    -- --------------------------------------------------------
    PROCEDURE process_queue (
        p_batch_size IN PLS_INTEGER DEFAULT 25
    );

    -- --------------------------------------------------------
    -- Send unsubscribe acknowledgement.
    -- Called from sub_api.unsubscribe after status update.
    -- Optional — can be disabled if too noisy.
    -- --------------------------------------------------------
    PROCEDURE send_unsubscribe_ack (
        p_subscriber_id IN NUMBER
    );

    -- --------------------------------------------------------
    -- Low-level send — used internally and by sub_newsletter.
    -- p_to_address  : recipient email
    -- p_to_name     : recipient name (for To: header)
    -- p_subject     : email subject line
    -- p_body_html   : HTML body
    -- p_body_text   : plain text fallback (auto-generated if NULL)
    -- Returns TRUE on success, FALSE on failure.
    -- --------------------------------------------------------
    FUNCTION send_email (
        p_to_address  IN VARCHAR2,
        p_to_name     IN VARCHAR2,
        p_subject     IN VARCHAR2,
        p_body_html   IN CLOB,
        p_body_text   IN CLOB DEFAULT NULL
    ) RETURN BOOLEAN;

    -- --------------------------------------------------------
    -- Shared branded email shell renderer.
    -- Exposed for SUB_NEWSLETTER, which renders bulk-send
    -- content before delegating transport to SEND_EMAIL.
    -- --------------------------------------------------------
    FUNCTION render_email_wrapper (
        p_content     IN CLOB,
        p_preheader   IN VARCHAR2 DEFAULT NULL
    ) RETURN CLOB;

    -- --------------------------------------------------------
    -- Config-backed URL helpers.
    -- --------------------------------------------------------
    FUNCTION public_base_url RETURN VARCHAR2;
    FUNCTION ords_base_url RETURN VARCHAR2;

END sub_email;
/
