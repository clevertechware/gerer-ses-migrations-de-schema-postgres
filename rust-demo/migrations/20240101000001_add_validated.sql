-- Migration de schéma simple : ajout d'une colonne booléenne avec valeur par défaut.
-- DDL rapide : sous PostgreSQL 11+, ajouter une colonne avec DEFAULT ne réécrit PAS
-- la table (la valeur par défaut est stockée dans le catalogue). Verrou bref, opération quasi instantanée.
ALTER TABLE users ADD COLUMN validated BOOLEAN NOT NULL DEFAULT false;
