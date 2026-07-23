-- Expand / Contract — phase 1 (expand) : on ajoute la colonne en NULLABLE.
-- Ajouter une colonne nullable sans DEFAULT est une opération de métadonnées : instantané,
-- pas de réécriture de table. Le code applicatif peut continuer à tourner sans connaître la colonne.
ALTER TABLE users ADD COLUMN email VARCHAR(255) NULL;
