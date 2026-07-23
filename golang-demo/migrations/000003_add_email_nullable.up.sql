-- Phase "expand" (1/3) : on ajoute la colonne en NULLABLE.
-- Impossible de backfiller les données ET poser la contrainte NOT NULL dans
-- la même migration : le backfill peut être long, et le faire dans la
-- transaction qui pose NOT NULL verrouillerait la table pendant tout ce temps.
ALTER TABLE users ADD COLUMN email VARCHAR(255) NULL;
