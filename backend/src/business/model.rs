use std::collections::HashSet;

use chrono::{DateTime, SubsecRound, Utc};
use uuid::Uuid;

/// Vuelta tal como la envía el móvil, todavía sin validar.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewLap {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
}

/// Vuelta aceptada. `received_at` solo existe aquí: el móvil no puede enviarla,
/// y eso lo garantiza el tipo en lugar de una comprobación.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Lap {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
    pub received_at: DateTime<Utc>,
}

impl Lap {
    pub fn receive(new: NewLap, received_at: DateTime<Utc>) -> Self {
        Self {
            id: new.id,
            driver_id: new.driver_id,
            track_id: new.track_id,
            lap_ms: new.lap_ms,
            // Precisión de microsegundos: es la que conservan los almacenes
            // habituales. Sin este ajuste, un reenvío idéntico con nanosegundos
            // parecería tener datos distintos.
            recorded_at: new.recorded_at.trunc_subsecs(6),
            received_at: received_at.trunc_subsecs(6),
        }
    }

    /// Compara lo que envió el móvil. `received_at` queda fuera porque cambia en
    /// cada intento y un reenvío no es un conflicto.
    pub fn same_submission(&self, other: &Lap) -> bool {
        self.id == other.id
            && self.driver_id == other.driver_id
            && self.track_id == other.track_id
            && self.lap_ms == other.lap_ms
            && self.recorded_at == other.recorded_at
    }
}

/// Identificadores válidos de pilotos y circuitos.
#[derive(Debug, Clone, Default)]
pub struct Catalog {
    pub driver_ids: HashSet<String>,
    pub track_ids: HashSet<String>,
}
