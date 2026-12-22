use async_trait::async_trait;
use chrono::{DateTime, Utc};
use uuid::Uuid;

use super::{Catalog, Lap, RepositoryError};

/// Lo que el negocio necesita de un almacén. El trait vive aquí, y no en
/// `persistence`, para que la dependencia apunte hacia el negocio.
#[async_trait]
pub trait RaceRepository: Send + Sync {
    async fn catalog(&self) -> Result<Catalog, RepositoryError>;

    /// Guarda la vuelta solo si su `id` está libre e indica si la guardó. Debe
    /// ser atómico: comprobar y guardar por separado permitiría duplicados
    /// cuando llegan dos envíos simultáneos.
    async fn insert_if_absent(&self, lap: &Lap) -> Result<bool, RepositoryError>;

    async fn find_lap(&self, id: Uuid) -> Result<Option<Lap>, RepositoryError>;

    async fn laps_by_track(&self, track_id: &str) -> Result<Vec<Lap>, RepositoryError>;

    async fn has_laps_received_after(
        &self,
        track_id: &str,
        instant: DateTime<Utc>,
    ) -> Result<bool, RepositoryError>;
}
