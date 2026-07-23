# Démo : migrations intégrées au démarrage (Go + golang-migrate)

Exemple de code accompagnant l'article de blog sur la gestion des migrations
de schéma PostgreSQL. Il illustre l'option « migration intégrée à
l'application, exécutée au démarrage » : le binaire embarque ses fichiers SQL
et applique les migrations manquantes avant d'ouvrir le pool de connexions et
de démarrer le serveur HTTP.

## Stack

- [`golang-migrate/migrate`](https://github.com/golang-migrate/migrate) (driver `pgx5`, source `iofs`)
- [`jackc/pgx/v5`](https://github.com/jackc/pgx) pour les requêtes applicatives
- `net/http` pour le serveur — pas de framework, la démo reste minimale

## Lancer la démo

```bash
make up   # démarre PostgreSQL (docker compose)
make run  # go run ./cmd/server
```

Au démarrage, le serveur :

1. applique les migrations manquantes (voir logs `running database migrations...`) ;
2. ouvre un pool `pgx` vers la base ;
3. écoute sur `:8080`.

Endpoints :

- `GET /healthz` → `200 OK`
- `GET /users` → liste des utilisateurs en JSON (table `users`, créée par les migrations)

Variables d'environnement (valeurs par défaut alignées sur `docker-compose.yml`) :
`DB_HOST` (localhost), `DB_PORT` (5432), `DB_USER` (demo), `DB_PASSWORD` (demo),
`DB_NAME` (demo), `DB_SSLMODE` (disable), `HTTP_ADDR` (:8080).

## Les 6 migrations

Le fichier `migrations/` illustre un cycle expand/contract complet pour
ajouter une colonne `email` obligatoire sur une table déjà en prod, sans
downtime :

| # | Fichier | Type | Intention |
|---|---|---|---|
| 1 | `create_users` | Schéma | Table `users` initiale |
| 2 | `add_validated` | Schéma (rapide) | `ADD COLUMN ... DEFAULT false` — pas de réécriture de table sous PG11+ |
| 3 | `add_email_nullable` | **Expand** 1/3 | `email` ajoutée en NULLABLE : le code peut déployer et écrire dans la colonne sans backfill préalable |
| 4 | `backfill_email` | **Expand** 2/3 (données) | `UPDATE` qui remplit `email` pour les lignes existantes — une migration de *données*, pas de schéma |
| 5 | `index_email` | **Expand** 3/3 | Index sur `email` avant de contraindre la colonne |
| 6 | `email_not_null` | **Contract** | Pose `NOT NULL`, avec un garde-fou qui échoue explicitement si des lignes ont encore un `email` NULL |

Points à noter :

- La migration 4 est une migration de **données**, pas de schéma : c'est le
  cas typique où un `ALTER ... NOT NULL` seul ne suffit pas, il faut d'abord
  peupler la colonne. Sur une grosse table on découperait ce backfill en
  lots plutôt que de faire un `UPDATE` unique (voir commentaire SQL dans le
  fichier).
- La migration 5 utilise un `CREATE INDEX` classique plutôt que
  `CONCURRENTLY` : golang-migrate exécute chaque fichier dans une
  transaction, et `CONCURRENTLY` ne peut pas tourner dans une transaction.
  En production, cette étape serait sortie du run transactionnel de
  l'application (script à part, ou outil supportant l'exécution hors
  transaction).
- La migration 6 illustre la phase « contract » : on ne resserre la
  contrainte qu'une fois certain que toutes les lignes sont conformes, avec
  un `DO $$ ... $$` qui fait échouer la migration de façon explicite plutôt
  que de laisser PostgreSQL renvoyer une erreur de contrainte générique.

## Rollback manuel (optionnel)

`make run` n'exécute que les migrations *up*. Pour tester une descente,
utilisez le CLI `migrate` (voir `Makefile`, cible `migrate-down`) :

```bash
go install -tags 'postgres' github.com/golang-migrate/migrate/v4/cmd/migrate@latest
make migrate-down
```

## Structure

```
cmd/server/main.go          — bootstrap : config, migrations, pool, HTTP
internal/database/migrate.go — RunMigrations() : wrapper golang-migrate
migrations/                 — fichiers SQL + embed.go (//go:embed *.sql)
```

Les migrations sont embarquées dans le binaire via `//go:embed`, combiné à la
source `iofs` de golang-migrate : le binaire compilé n'a besoin d'aucun accès
au système de fichiers pour se migrer lui-même.
