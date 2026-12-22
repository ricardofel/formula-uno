//! Repositorio en memoria para probar las reglas sin PostgreSQL.

use std::{collections::HashMap, sync::Mutex};

use async_trait::async_trait;
use chrono::{DateTime, Utc};
use uuid::Uuid;

use super::{Catalog, Lap, RaceRepository, RepositoryError};

#[derive(Default)]
pub struct InMemoryRaceRepository {
    laps: Mutex<HashMap<Uuid, Lap>>,
}

#[async_trait]
impl RaceRepository for InMemoryRaceRepository {
    async fn catalog(&self) -> Result<Catalog, RepositoryError> {
        Ok(Catalog {
            driver_ids: (1..=12).map(|n| format!("drv-{n:02}")).collect(),
            track_ids: ["trk-costa", "trk-sierra", "trk-puerto"]
                .map(String::from)
                .into(),
        })
    }

    async fn insert_if_absent(&self, lap: &Lap) -> Result<bool, RepositoryError> {
        let mut laps = self.laps.lock().unwrap();
        if laps.contains_key(&lap.id) {
            return Ok(false);
        }
        laps.insert(lap.id, lap.clone());
        Ok(true)
    }

    async fn find_lap(&self, id: Uuid) -> Result<Option<Lap>, RepositoryError> {
        Ok(self.laps.lock().unwrap().get(&id).cloned())
    }

    async fn laps_by_track(&self, track_id: &str) -> Result<Vec<Lap>, RepositoryError> {
        let laps = self.laps.lock().unwrap();
        Ok(laps
            .values()
            .filter(|lap| lap.track_id == track_id)
            .cloned()
            .collect())
    }

    async fn has_laps_received_after(
        &self,
        track_id: &str,
        instant: DateTime<Utc>,
    ) -> Result<bool, RepositoryError> {
        let laps = self.laps.lock().unwrap();
        Ok(laps
            .values()
            .any(|lap| lap.track_id == track_id && lap.received_at > instant))
    }
}
