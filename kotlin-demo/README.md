# Démo — Migrations de schéma PostgreSQL avec Kotlin, Spring Boot & Liquibase

Exemple de code compagnon de l'article de blog sur la gestion des migrations de
schéma PostgreSQL. Application Kotlin + Spring Boot minimale mais réaliste, qui
démontre le pattern **« les migrations s'exécutent automatiquement au démarrage
de l'application »** (intégration Liquibase par défaut de Spring Boot).

## Versions

- Spring Boot **3.3.2**
- Kotlin **2.0.0** (JVM toolchain **21**)
- Liquibase **core** (version gérée par le BOM Spring Boot, ~4.27)
- PostgreSQL **16** (via Docker)

## Ce que ça démontre

C'est l'**option 1** de l'article : `spring.liquibase.enabled: true` (activé par
défaut dès que `liquibase-core` est sur le classpath). Au démarrage du contexte
Spring, l'auto-configuration `LiquibaseAutoConfiguration` lit le changelog maître
`classpath:db/changelog/db.changelog-master.yaml` et applique tous les changeSets
en attente, dans l'ordre, **avant** que l'application ne commence à servir du
trafic. Aucune étape manuelle, aucun outil externe : on lance l'app, le schéma
est à jour.

## Lancer la démo

```bash
# 1. Démarrer PostgreSQL
docker compose up -d

# 2. Lancer l'application (les migrations s'exécutent au démarrage)
./gradlew bootRun
```

Puis :

```bash
curl http://localhost:8080/healthz     # -> ok
curl http://localhost:8080/users       # -> [] au départ (aucune donnée insérée)
```

La table `users` est vide au départ : la démo se concentre sur le schéma et le
déroulé des migrations, pas sur les données applicatives. Le backfill (changeSet
004) s'exécute donc sur une table vide, mais illustre le pattern.

Pour observer le suivi des migrations :

```sql
SELECT id, author, filename, dateexecuted FROM databasechangelog ORDER BY orderexecuted;
```

## Les 6 changeSets — expand / contract en pratique

| # | Fichier | Rôle | Phase |
|---|---------|------|-------|
| 001 | `001-create-users.yaml` | `createTable users` (id, name, created_at) | init |
| 002 | `002-add-validated.yaml` | `addColumn validated boolean NOT NULL DEFAULT false` | migration simple |
| 003 | `003-add-email-nullable.yaml` | `addColumn email varchar nullable` | **expand** 1 |
| 004 | `004-backfill-email.yaml` | `UPDATE ... SET email` (backfill DML) | **expand** 2 |
| 005 | `005-index-email.yaml` | `createIndex idx_users_email` | **expand** 3 |
| 006 | `006-email-not-null.yaml` | `addNotNullConstraint email` (avec garde) | **contract** |

### Migration simple (002)

Ajout d'une colonne `validated` avec valeur par défaut. Depuis **PostgreSQL 11**,
ajouter une colonne avec un `DEFAULT` (même `NOT NULL`) ne réécrit plus la table :
c'est du DDL rapide avec un verrou très bref. C'est la migration « sans danger »
type.

### Expand / contract (003 → 006)

Rendre `email` obligatoire ne se fait pas en une seule migration destructive. On
étale le changement pour qu'à **chaque étape le schéma reste compatible avec le
code déployé** (ancien comme nouveau) :

1. **Expand** — on ajoute `email` en **nullable** (003). Le code existant continue
   de fonctionner, le nouveau code peut commencer à écrire l'email.
2. **Backfill** — on remplit les lignes existantes (004). En production, ce
   `UPDATE` doit être **batché par lots** pour éviter un verrou long et une
   accumulation massive de WAL. Le SQL est isolé dans
   `sql/backfill-email.sql` et référencé via le changeType `sqlFile` : c'est
   l'approche idiomatique dès que le SQL dépasse une ligne triviale ou doit
   rester lisible et relu en revue de code.
3. **Index** — on crée l'index (005), une fois les données présentes.
4. **Contract** — une fois tout le code migré et les données propres, on
   **resserre** le schéma en passant `email` à `NOT NULL` (006).

## Deux pièges réels mis en avant

### Garde `preConditions` / `sqlCheck` (changeSet 006)

Le passage à `NOT NULL` est protégé par une pré-condition :

```yaml
preConditions:
  onFail: HALT
  - sqlCheck:
      expectedResult: "0"
      sql: SELECT COUNT(*) FROM users WHERE email IS NULL
```

Si une seule ligne a encore `email IS NULL`, la migration **s'arrête net**
(`onFail: HALT`) avec un message clair, **avant** de tenter l'`ALTER TABLE`.
C'est la philosophie « échouer tôt et clairement » : on refuse d'entrer dans une
migration qui échouerait de toute façon au milieu, dans un état difficile à
diagnostiquer.

### `CREATE INDEX CONCURRENTLY` et la transaction (changeSet 005)

Le changeType `createIndex` de Liquibase génère un `CREATE INDEX` **classique**,
qui pose un verrou sur les écritures de la table pendant toute la construction.
Sur une grosse table en production, on veut un `CREATE INDEX CONCURRENTLY`
(pas de verrou bloquant). Mais `CONCURRENTLY` **ne peut pas s'exécuter dans une
transaction**, or Liquibase enveloppe chaque changeSet dans une transaction par
défaut. Il faut donc :

```yaml
- changeSet:
    id: "005-concurrent"
    author: pcavezzan
    runInTransaction: false          # indispensable pour CONCURRENTLY
    changes:
      - sql:
          sql: CREATE INDEX CONCURRENTLY idx_users_email ON users (email);
```

Pour que **cette démo tourne de bout en bout simplement**, on utilise le
`createIndex` standard (verrou bref, table de démo minuscule). Le bloc ci-dessus
est ce que l'on écrirait en production.

## Structure

```
kotlin-demo/
├── src/main/
│   ├── kotlin/com/demo/migrationsdemo/
│   │   ├── MigrationsDemoApplication.kt   # @SpringBootApplication + main
│   │   ├── User.kt                        # data class
│   │   └── UserController.kt              # GET /healthz, GET /users (JdbcTemplate)
│   └── resources/
│       ├── application.yml
│       └── db/changelog/
│           ├── db.changelog-master.yaml   # include des 6 fichiers
│           ├── 001-create-users.yaml
│           ├── 002-add-validated.yaml
│           ├── 003-add-email-nullable.yaml
│           ├── 004-backfill-email.yaml
│           ├── 005-index-email.yaml
│           ├── 006-email-not-null.yaml
│           └── sql/backfill-email.sql
├── docker-compose.yml
├── build.gradle.kts
├── settings.gradle.kts
└── README.md
```

> Note : le wrapper Gradle (`gradlew`) n'est pas versionné dans cet exemple.
> Générez-le avec `gradle wrapper --gradle-version 8.8` si nécessaire, ou lancez
> avec un Gradle 8.8+ installé localement.
