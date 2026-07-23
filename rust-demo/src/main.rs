use std::env;

use axum::extract::State;
use axum::http::StatusCode;
use axum::{routing::get, Json, Router};
use serde::Serialize;
use sqlx::postgres::PgPoolOptions;
use sqlx::PgPool;

// After all migrations have run, `email` is NOT NULL, so `String` (not Option) is correct.
#[derive(Serialize, sqlx::FromRow)]
struct User {
    id: i32,
    name: String,
    validated: bool,
    email: String,
}

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let database_url =
        env::var("DATABASE_URL").expect("DATABASE_URL must be set (see .env.example)");

    let pool = PgPoolOptions::new()
        .max_connections(5)
        .connect(&database_url)
        .await?;

    // Option 1: migrations embedded in the binary, applied at startup.
    // `sqlx::migrate!` embeds the ./migrations directory at compile time.
    println!("Applying database migrations...");
    sqlx::migrate!("./migrations").run(&pool).await?;
    println!("Migrations applied.");

    let app = Router::new()
        .route("/healthz", get(healthz))
        .route("/users", get(list_users))
        .with_state(pool);

    let listener = tokio::net::TcpListener::bind("0.0.0.0:3000").await?;
    println!("Listening on http://0.0.0.0:3000");
    axum::serve(listener, app).await?;

    Ok(())
}

async fn healthz() -> StatusCode {
    StatusCode::OK
}

async fn list_users(State(pool): State<PgPool>) -> Result<Json<Vec<User>>, (StatusCode, String)> {
    // Runtime query (not the compile-time `query_as!` macro) so the crate builds
    // without a live database or a prepared `.sqlx` cache.
    let users = sqlx::query_as::<_, User>("SELECT id, name, validated, email FROM users ORDER BY id")
        .fetch_all(&pool)
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))?;

    Ok(Json(users))
}
