-- Transactional email intent queue. Apply only after confirming the target database.
BEGIN;

CREATE TABLE email_outbox (
    id UUID PRIMARY KEY,
    recipient_email VARCHAR(320) NOT NULL,
    recipient_user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    recipient_type VARCHAR(16) NOT NULL,
    CONSTRAINT ck_email_outbox_recipient_type CHECK (recipient_type IN ('USER', 'ADMIN', 'SYSTEM')),
    CONSTRAINT ck_email_outbox_recipient_user CHECK (
        (recipient_type = 'USER' AND recipient_user_id IS NOT NULL)
        OR (recipient_type <> 'USER' AND recipient_user_id IS NULL)
    ),
    event_id UUID,
    event_type VARCHAR(64) NOT NULL,
    subject VARCHAR(255) NOT NULL,
    template_key VARCHAR(80) NOT NULL,
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    status VARCHAR(16) NOT NULL DEFAULT 'PENDING',
    attempts INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 5,
    next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    locked_at TIMESTAMPTZ,
    locked_by VARCHAR(128),
    last_error TEXT,
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    sent_at TIMESTAMPTZ,
    CONSTRAINT ck_email_outbox_status CHECK (status IN ('PENDING', 'PROCESSING', 'SENT', 'FAILED')),
    CONSTRAINT ck_email_outbox_attempts CHECK (attempts >= 0 AND max_attempts > 0 AND attempts <= max_attempts)
);

CREATE INDEX ix_email_outbox_pending_due
    ON email_outbox (next_attempt_at, created_at) WHERE status = 'PENDING';
CREATE INDEX ix_email_outbox_processing_lease
    ON email_outbox (locked_at) WHERE status = 'PROCESSING';

COMMIT;
