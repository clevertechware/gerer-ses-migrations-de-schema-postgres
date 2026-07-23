# Demo Rust — migrations embarquées dans le binaire (`sqlx::migrate!`)

Exemple compagnon de l'article de blog sur la gestion des migrations de schéma PostgreSQL.
Il illustre l'**option 1 : les migrations sont embarquées dans le binaire et appliquées au
démarrage de l'application**, avec [`axum`](https://github.com/tokio-rs/axum) +
[`sqlx`](https://github.com/launchbadge/sqlx).

## Ce que ça démontre

Au démarrage, l'application :

1. ouvre un pool de connexions PostgreSQL (`PgPoolOptions`) ;
2. applique les migrations **avant** d'accepter le moindre trafic, via
   `sqlx::migrate!("./migrations").run(&pool)` ;
3. démarre un serveur HTTP minimal.

`sqlx::migrate!` **embarque le répertoire `./migrations` à la compilation** : les fichiers SQL
sont inclus dans le binaire. Pas besoin d'expédier les `.sql` à côté de l'exécutable, ni de
lancer un outil de migration séparé en production. sqlx tient une table `_sqlx_migrations`
(version + checksum) pour n'appliquer que ce qui manque, et refuse de démarrer si un fichier
déjà appliqué a été modifié (checksum divergent).

## Prérequis

- Rust stable (édition 2021)
- Docker (pour la base PostgreSQL locale)

## Lancer le demo

```bash
# 1. Démarrer PostgreSQL
docker compose up -d

# 2. Configurer la variable d'environnement
cp .env.example .env
# main.rs lit DATABASE_URL depuis l'environnement (pas de dotenv pour garder les deps minimales) :
set -a; source .env; set +a

# 3. Compiler et lancer (les migrations s'appliquent au démarrage)
cargo run
```

Puis :

```bash
curl localhost:3000/healthz      # 200 OK
curl localhost:3000/users        # [] au départ

# Insérer une ligne. Après la migration 5, la colonne email est NOT NULL : il faut la fournir.
docker compose exec db psql -U demo -d demo \
  -c "INSERT INTO users (name, email) VALUES ('Alice', 'alice@example.com');"
curl localhost:3000/users
```

> Note : le backfill (migration 3) ne remplit que les lignes **présentes au moment où la
> migration tourne**. Une fois toutes les migrations passées, `email` est `NOT NULL` : les
> nouvelles lignes doivent fournir un email (essayer un `INSERT (name)` seul échoue — c'est
> exactement la contrainte de la phase *contract* qui fait son travail).

## Les 6 migrations, phase par phase

Les migrations sqlx « simples » (forward-only) sont un fichier `.sql` unique par version,
préfixé d'un timestamp. (Le format réversible `.up.sql` / `.down.sql` existe aussi ; on reste
ici sur le format simple, le plus courant.)

| # | Fichier | Type | Rôle |
|---|---------|------|------|
| 0 | `create_users` | schéma | Table initiale `users`. |
| 1 | `add_validated` | schéma simple | `ADD COLUMN validated BOOLEAN NOT NULL DEFAULT false`. DDL rapide : sous PG 11+, pas de réécriture de table. |
| 2 | `add_email_nullable` | schéma (expand 1) | `ADD COLUMN email ... NULL`. Opération de métadonnées, instantanée. |
| 3 | `backfill_email` | **données (DML)** (expand 2) | `UPDATE` pour remplir les lignes existantes. À batcher en production. |
| 4 | `index_email` | schéma (expand 3) | `CREATE INDEX` sur `email`. Voir le caveat ci-dessous. |
| 5 | `email_not_null` | schéma (contract) | `SET NOT NULL`, précédé d'un garde-fou qui échoue s'il reste des emails NULL. |

### Le pattern Expand / Contract

Passer une colonne existante en `NOT NULL` d'un coup, sur une table peuplée, échoue (lignes
NULL) ou verrouille. On procède donc en plusieurs étapes déployables indépendamment :

- **Expand** — on ajoute sans casser : colonne *nullable* (migration 2), on **backfille** les
  données (migration 3), on **indexe** (migration 4). Pendant cette phase, l'ancienne et la
  nouvelle version du code coexistent.
- **Contract** — une fois toutes les lignes remplies et le code à jour, on **resserre** la
  contrainte : `SET NOT NULL` (migration 5). Le garde-fou `DO $$ ... RAISE EXCEPTION ... $$`
  transforme un éventuel oubli de backfill en échec explicite plutôt qu'en erreur silencieuse.

## ⚠️ Le gotcha à connaître : `CREATE INDEX CONCURRENTLY` et les transactions sqlx

**sqlx exécute chaque migration dans une transaction par défaut.** Or PostgreSQL **interdit**
`CREATE INDEX CONCURRENTLY` à l'intérieur d'un bloc transactionnel :

```
ERROR: CREATE INDEX CONCURRENTLY cannot run inside a transaction block
```

Un `CREATE INDEX` classique (celui utilisé ici) pose un **verrou en écriture** sur la table
pendant toute la construction de l'index — acceptable pour un demo, problématique sur une table
de production chaude. En production on veut la version `CONCURRENTLY`, qui ne bloque pas les
écritures... mais qui ne peut donc pas tourner dans la transaction de sqlx.

Deux façons de gérer ça :

**Option A — annoter la migration `-- no-transaction` (sqlx 0.7+ / 0.8).**
sqlx sait exécuter une migration **hors transaction** si sa toute première ligne est
l'annotation `-- no-transaction` (le migrateur positionne alors le flag `no_tx` sur cette
migration). On peut alors écrire :

```sql
-- no-transaction
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_users_email ON users(email);
```

Contrepartie : hors transaction, une création qui échoue laisse un index `INVALID` et marque la
migration comme *dirty* dans `_sqlx_migrations`. Il faut alors nettoyer manuellement
(`DROP INDEX ...`) et retirer/réparer la ligne avant de rejouer.

**Option B — sortir cette étape du flot embarqué.** On laisse le `CREATE INDEX CONCURRENTLY`
hors du binaire et on le joue hors-bande avec le CLI (`sqlx migrate run`, éventuellement
`--ignore-missing`) ou via un outil d'orchestration de schéma. Le binaire n'embarque alors que
les migrations transactionnelles.

Pour que ce demo **tourne de bout en bout sans configuration particulière**, la migration 4
utilise un `CREATE INDEX IF NOT EXISTS` **non concurrent**. Le fichier
`migrations/20240101000004_index_email.sql` documente les deux options ci-dessus en commentaire.

## Stack

- `axum` 0.8 — serveur HTTP (`GET /healthz`, `GET /users`)
- `sqlx` 0.8 — pool PostgreSQL + migrations embarquées (features `runtime-tokio`, `postgres`,
  `macros`, `migrate`)
- `tokio` 1 — runtime async

On utilise `sqlx::query_as::<_, User>(...)` (forme **runtime**) et non le macro compile-time
`query_as!`, afin que le crate compile sans base de données vivante ni cache `.sqlx` prégénéré.
