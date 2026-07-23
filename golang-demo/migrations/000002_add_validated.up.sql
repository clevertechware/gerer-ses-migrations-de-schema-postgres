-- DDL rapide : DEFAULT constant, pas de réécriture de table sous PostgreSQL 11+.
-- PostgreSQL stocke le défaut dans le catalogue et l'applique à la lecture,
-- donc cette migration ne verrouille pas longtemps la table même si elle est
-- volumineuse.
ALTER TABLE users ADD COLUMN validated BOOLEAN NOT NULL DEFAULT false;
