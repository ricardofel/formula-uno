use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

use crate::business::{BatchOutcome, LeaderboardSnapshot, NewLap};

use super::error::reason_code;

#[derive(Deserialize)]
pub struct LapRequest {
    id: Uuid,
    driver_id: String,
    track_id: String,
    lap_ms: i64,
    recorded_at: DateTime<Utc>,
}

impl From<LapRequest> for NewLap {
    fn from(request: LapRequest) -> Self {
        Self {
            id: request.id,
            driver_id: request.driver_id,
            track_id: request.track_id,
            lap_ms: request.lap_ms,
            recorded_at: request.recorded_at,
        }
    }
}

/// Las vueltas se leen primero como JSON genérico. Si se exigiera el tipo
/// completo, un solo campo mal formado haría fallar el lote entero.
#[derive(Deserialize)]
pub struct BatchRequest {
    pub laps: Vec<Value>,
}

#[derive(Serialize)]
pub struct LapResult {
    /// Se devuelve tal como llegó, para que el móvil pueda emparejarlo aunque no
    /// sea un UUID válido.
    id: Value,
    status: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    reason: Option<&'static str>,
}

impl LapResult {
    pub fn new(id: Value, outcome: BatchOutcome) -> Self {
        let (status, reason) = match outcome {
            BatchOutcome::Accepted => ("accepted", None),
            BatchOutcome::Duplicate => ("duplicate", None),
            BatchOutcome::Rejected(reason) => ("rejected", Some(reason_code(reason))),
        };
        Self { id, status, reason }
    }
}

#[derive(Serialize)]
pub struct BatchResponse {
    pub results: Vec<LapResult>,
}

#[derive(Deserialize)]
pub struct LeaderboardQuery {
    pub track_id: String,
    pub updated_after: Option<DateTime<Utc>>,
}

#[derive(Serialize)]
pub struct LeaderboardResponse {
    track_id: String,
    changed: bool,
    server_time: DateTime<Utc>,
    entries: Vec<EntryResponse>,
}

#[derive(Serialize)]
struct EntryResponse {
    position: usize,
    driver_id: String,
    best_lap_ms: i64,
    points: u32,
}

impl LeaderboardResponse {
    pub fn new(track_id: String, snapshot: LeaderboardSnapshot) -> Self {
        Self {
            track_id,
            changed: snapshot.changed,
            server_time: snapshot.server_time,
            entries: snapshot
                .entries
                .into_iter()
                .map(|entry| EntryResponse {
                    position: entry.position,
                    driver_id: entry.driver_id,
                    best_lap_ms: entry.best_lap_ms,
                    points: entry.points,
                })
                .collect(),
        }
    }
}
