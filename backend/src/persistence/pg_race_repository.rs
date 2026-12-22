use async_trait::async_trait;
use chrono::{DateTime, Utc};
use sqlx::{FromRow, PgPool, postgres::PgPoolOptions};
use uuid::Uuid;

use crate::business::{Catalog, Lap, RaceRepository, RepositoryError};

pub struct PgRaceRepository {
    pool: PgPool,
}

impl PgRaceRepository {
    /// Conecta y aplica las migraciones, así la API nunca atiende peticiones con
    /// un esquema antiguo.
    pub async fn connect(database_url: &str) -> Result<Self, RepositoryError> {
        let pool = PgPoolOptions::new()
            .max_connections(10)
            .connect(database_url)
            .await
            .map_err(RepositoryError::new)?;
        sqlx::migrate!()
            .run(&pool)
            .await
            .map_err(RepositoryError::new)?;
        Ok(Self { pool })
    }
}

/// Fila de `laps`. Es un tipo aparte de `Lap` para que el dominio no dependa de
/// cómo se llaman o se guardan las columnas.
#[derive(FromRow)]
struct LapRow {
    id: Uuid,
    driver_id: String,
    track_id: String,
    lap_ms: i64,
    recorded_at: DateTime<Utc>,
    received_at: DateTime<Utc>,
}

impl From<LapRow> for Lap {
    fn from(row: LapRow) -> Self {
        Self {
            id: row.id,
            driver_id: row.driver_id,
            track_id: row.track_id,
            lap_ms: row.lap_ms,
            recorded_at: row.recorded_at,
            received_at: row.received_at,
        }
    }
}

#[async_trait]
impl RaceRepository for PgRaceRepository {
    async fn catalog(&self) -> Result<Catalog, RepositoryError> {
        let driver_ids: Vec<String> = sqlx::query_scalar("SELECT id FROM drivers")
            .fetch_all(&self.pool)
            .await
            .map_err(RepositoryError::new)?;
        let track_ids: Vec<String> = sqlx::query_scalar("SELECT id FROM tracks")
            .fetch_all(&self.pool)
            .await
            .map_err(RepositoryError::new)?;
        Ok(Catalog {
            driver_ids: driver_ids.into_iter().collect(),
            track_ids: track_ids.into_iter().collect(),
        })
    }

    async fn insert_if_absent(&self, lap: &Lap) -> Result<bool, RepositoryError> {
        // Una sola sentencia: PostgreSQL resuelve la carrera entre dos envíos
        // simultáneos con la clave primaria, sin bloqueos en la aplicación.
        let result = sqlx::query(
            "INSERT INTO laps (id, driver_id, track_id, lap_ms, recorded_at, received_at)
             VALUES ($1, $2, $3, $4, $5, $6)
             ON CONFLICT (id) DO NOTHING",
        )
        .bind(lap.id)
        .bind(&lap.driver_id)
        .bind(&lap.track_id)
        .bind(lap.lap_ms)
        .bind(lap.recorded_at)
        .bind(lap.received_at)
        .execute(&self.pool)
        .await
        .map_err(RepositoryError::new)?;
        Ok(result.rows_affected() == 1)
    }

    async fn find_lap(&self, id: Uuid) -> Result<Option<Lap>, RepositoryError> {
        let row: Option<LapRow> = sqlx::query_as("SELECT * FROM laps WHERE id = $1")
            .bind(id)
            .fetch_optional(&self.pool)
            .await
            .map_err(RepositoryError::new)?;
        Ok(row.map(Lap::from))
    }

    async fn laps_by_track(&self, track_id: &str) -> Result<Vec<Lap>, RepositoryError> {
        let rows: Vec<LapRow> = sqlx::query_as("SELECT * FROM laps WHERE track_id = $1")
            .bind(track_id)
            .fetch_all(&self.pool)
            .await
            .map_err(RepositoryError::new)?;
        Ok(rows.into_iter().map(Lap::from).collect())
    }

    async fn has_laps_received_after(
        &self,
        track_id: &str,
        instant: DateTime<Utc>,
    ) -> Result<bool, RepositoryError> {
        sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM laps WHERE track_id = $1 AND received_at > $2)",
        )
        .bind(track_id)
        .bind(instant)
        .fetch_one(&self.pool)
        .await
        .map_err(RepositoryError::new)
    }
}
