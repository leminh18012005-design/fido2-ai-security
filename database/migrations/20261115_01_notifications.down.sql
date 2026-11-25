-- Roll back only the notification inbox introduced by 20261115_01_notifications.sql.
BEGIN;
DROP TABLE notifications;
COMMIT;
