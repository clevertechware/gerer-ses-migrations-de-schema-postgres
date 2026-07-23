-- Backfill DML de la colonne email.
-- En production, batcher par lots (ex. WHERE id BETWEEN ... AND ...) pour
-- eviter un verrou long et une accumulation massive de WAL sur une grosse table.
UPDATE users SET email = CONCAT('user-', id, '@example.com') WHERE email IS NULL;
