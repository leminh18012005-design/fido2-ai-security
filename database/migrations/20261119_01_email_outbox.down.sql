-- Roll back only the email outbox table introduced by 20261119_01_email_outbox.sql.
BEGIN;
DROP TABLE email_outbox;
COMMIT;
