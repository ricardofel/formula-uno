//! Solo conecta las capas: es el único lugar que conoce a las tres.

mod business;
mod persistence;
mod presentation;

use std::{env, error::Error, sync::Arc};

use business::RaceService;
use persistence::PgRaceRepository;
use tokio::net::TcpListener;

#[tokio::main]
async fn main() -> Result<(), Box<dyn Error>> {
    tracing_subscriber::fmt().init();

    let database_url = env::var("DATABASE_URL").map_err(|_| "falta la variable DATABASE_URL")?;
    let address = env::var("BIND_ADDRESS").unwrap_or_else(|_| "0.0.0.0:8080".into());

    let repository = PgRaceRepository::connect(&database_url).await?;
    let service = RaceService::new(Arc::new(repository));

    let listener = TcpListener::bind(&address).await?;
    tracing::info!("API escuchando en {address}");
    axum::serve(listener, presentation::router(service)).await?;
    Ok(())
}
