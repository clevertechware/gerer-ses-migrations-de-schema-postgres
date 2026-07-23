DB_DSN := postgres://demo:demo@localhost:5432/demo?sslmode=disable

.PHONY: up down run migrate-down

up:
	docker compose up -d

down:
	docker compose down

run:
	go run ./cmd/server

# Nécessite le CLI golang-migrate (optionnel) :
#   go install -tags 'postgres' github.com/golang-migrate/migrate/v4/cmd/migrate@latest
# Redescend d'une migration, pour expérimenter en dehors de l'app.
migrate-down:
	migrate -path migrations -database "$(DB_DSN)" down 1
