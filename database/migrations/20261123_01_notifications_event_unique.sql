-- Repair/ensure idempotency index for event notifications.
-- NULL related_event_id values remain repeatable under PostgreSQL UNIQUE semantics.
BEGIN;

CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_recipient_event
    ON notifications (user_id, related_event_id);

COMMIT;
