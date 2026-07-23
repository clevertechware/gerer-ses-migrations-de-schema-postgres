-- Expand / Contract — phase 2 (backfill) : migration de DONNÉES (DML), pas de schéma.
-- On remplit la colonne pour les lignes existantes.
-- En production, sur une grosse table, NE PAS faire un seul UPDATE massif :
-- il pose un verrou long et fait gonfler le WAL. Traiter par lots (batch) avec des
-- bornes sur l'id (WHERE id BETWEEN ...) et un commit par lot.
UPDATE users SET email = CONCAT('user-', id, '@example.com') WHERE email IS NULL;
