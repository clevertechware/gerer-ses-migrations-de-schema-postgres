-- Phase "expand" (2/3) : migration de DONNÉES, pas de schéma.
-- Sur une table volumineuse, ce backfill peut être lent et bloquant : en
-- production on le découperait en lots (batch UPDATE par tranche d'id, avec
-- pause entre chaque lot) plutôt que de faire un seul UPDATE massif.
UPDATE users SET email = CONCAT('user-', id, '@example.com') WHERE email IS NULL;
