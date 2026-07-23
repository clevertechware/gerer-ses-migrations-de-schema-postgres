-- Phase "contract" : on ne pose la contrainte NOT NULL qu'une fois certain
-- que le backfill (migration 000004) a bien traité toutes les lignes. Le
-- garde-fou ci-dessous fait échouer la migration explicitement plutôt que de
-- laisser ALTER TABLE échouer avec un message SQL générique.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM users WHERE email IS NULL) THEN
        RAISE EXCEPTION 'Found users with NULL email — run data migration first';
    END IF;
END $$;

ALTER TABLE users ALTER COLUMN email SET NOT NULL;
