-- Expand / Contract — phase finale (contract) : on resserre la contrainte.
-- Garde-fou : on refuse de poser NOT NULL s'il reste des lignes non backfillées.
-- Cela transforme une erreur silencieuse potentielle en échec explicite de migration.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM users WHERE email IS NULL) THEN
        RAISE EXCEPTION 'Found users with NULL email — run data migration first';
    END IF;
END $$;

ALTER TABLE users ALTER COLUMN email SET NOT NULL;
