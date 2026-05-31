# Transactional Email Queue

## Purpose

Public subscribe requests should not block on SMTP delivery. The subscribe endpoint should record consent intent, enqueue the confirmation email, commit, and return the existing `ok` response quickly.

This is a planned design change. The current implementation still sends confirmation email synchronously from `sub_api.subscribe`.

## Target Flow

```text
POST /subscriber/subscribe
  -> sub_api.subscribe
  -> insert/update SUBSCRIBERS
  -> insert EMAIL_QUEUE row
  -> commit
  -> return {"status":"ok", "message":"Check your inbox..."}

JOB_PROCESS_EMAIL_QUEUE
  -> sub_email.process_email_queue
  -> send confirmation email
  -> mark queue row SENT or FAILED
```

## EMAIL_QUEUE Table

| Column | Purpose |
|---|---|
| email_queue_id | Primary key |
| email_type | `CONFIRM_SUBSCRIPTION`, later `UNSUBSCRIBE_ACK` |
| subscriber_id | Subscriber to email |
| status | `PENDING`, `IN_PROGRESS`, `SENT`, `FAILED` |
| attempt_count | Number of send attempts |
| next_attempt_ts | Scheduler eligibility timestamp |
| last_attempt_ts | Most recent attempt timestamp |
| sent_ts | Successful send timestamp |
| last_error | Last observed failure |
| created_ts | Queue creation timestamp |
| updated_ts | Last state change timestamp |

## Package Changes

Extend `sub_email` with:

```sql
procedure enqueue_confirmation(p_subscriber_id in number);
procedure process_email_queue(p_limit in number default 20);
```

`sub_api.subscribe` should call `enqueue_confirmation` instead of `send_confirmation`.

## Scheduler

Add one recurring job:

```text
JOB_PROCESS_EMAIL_QUEUE
```

Suggested interval: every 1 or 2 minutes. Confirmation email is not an authentication/MFA flow, so this delay is acceptable.

## Retry Rules

Initial target:

- process small batches, for example 20 rows per run
- retry transient failures up to a fixed maximum, for example 5 attempts
- set `next_attempt_ts` with a simple backoff
- leave exhausted rows as `FAILED`
- preserve `last_error` for admin review

## Development Behaviour

When SMTP credentials are not configured, queue processing should mark rows `FAILED` with a clear reason. The subscribe request should still return quickly.

## Acceptance Tests

- Subscribe creates a `PENDING` subscriber.
- Subscribe creates a `PENDING` email queue row.
- Subscribe does not call SMTP directly.
- Queue processor marks a row `SENT` when SMTP succeeds.
- Queue processor marks a row `FAILED` when SMTP credentials are missing or delivery fails.
- Failed rows are visible for admin review.
