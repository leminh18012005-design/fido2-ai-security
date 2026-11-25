-- Additive notification inbox. Apply only after confirming the target database.
BEGIN;

CREATE TABLE notifications (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(160) NOT NULL,
    message TEXT NOT NULL,
    notification_type VARCHAR(40) NOT NULL,
    severity VARCHAR(16) NOT NULL DEFAULT 'info',
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    read_at TIMESTAMPTZ,
    related_event_id UUID
);

CREATE INDEX ix_notifications_user_id ON notifications(user_id);
CREATE INDEX ix_notifications_user_created
    ON notifications(user_id, created_at DESC);
CREATE UNIQUE INDEX uq_notifications_recipient_event
    ON notifications(user_id, related_event_id);

COMMIT;
