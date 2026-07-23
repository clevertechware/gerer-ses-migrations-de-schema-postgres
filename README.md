# Gérer ses migrations de schéma PostgreSQL

Exemples de code accompagnant l'article de blog *« Gérer ses migrations de
schéma PostgreSQL »*. Trois implémentations du même scénario — trois
écosystèmes différents, une seule stratégie : **migrations intégrées à
l'application, exécutées au démarrage** (option 1 de l'article).

Chaque démo applique les mêmes 6 migrations sur une table `users` :

1. Création de la table
2. Migration de schéma simple — `ADD COLUMN validated BOOLEAN NOT NULL DEFAULT false`
3. Expand — ajout d'une colonne `email` nullable
4. Expand — backfill (migration de *données*) de `email`
5. Expand — index sur `email`
6. Contract — garde-fou puis `SET NOT NULL` sur `email`

Le pattern *expand / contract* (phases 3 à 6) illustre comment durcir un
schéma déjà en production sans bloquer la base ni casser le code en cours de
déploiement.

## Démos

| Répertoire | Stack | Outil de migration |
|---|---|---|
| [`golang-demo/`](golang-demo/) | Go + `net/http` + pgx | [golang-migrate](https://github.com/golang-migrate/migrate) |
| [`rust-demo/`](rust-demo/) | Rust + axum + sqlx | [sqlx migrate](https://github.com/launchbadge/sqlx) |
| [`kotlin-demo/`](kotlin-demo/) | Kotlin + Spring Boot + JdbcTemplate | [Liquibase](https://www.liquibase.com/) |

Chaque démo est autonome : son propre `docker-compose.yml` (PostgreSQL 16),
son README avec les instructions de lancement, et les mêmes garde-fous que
dans l'article (échec explicite si la phase 6 tourne avant le backfill).

## Lancer une démo

```bash
cd golang-demo   # ou rust-demo / kotlin-demo
docker compose up -d
# voir le README du répertoire pour la suite (make run / cargo run / ./gradlew bootRun)
```

## Article complet

L'article détaille les trois stratégies de migration (intégrée, séparée,
manuelle), le piège des verrous PostgreSQL, et pourquoi le choix dépend du
nombre de réplicas et de la criticité des données.
