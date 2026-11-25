-- Replace the legacy global event-id uniqueness with recipient-scoped idempotency.
-- The unique index on (user_id, related_event_id) permits multiple NULL event IDs.
BEGIN;

CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_recipient_event
    ON public.notifications (user_id, related_event_id);

DROP INDEX IF EXISTS public.uq_notifications_related_event;

COMMIT;
