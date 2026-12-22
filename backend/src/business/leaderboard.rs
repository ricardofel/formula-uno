use std::collections::HashSet;

use super::Lap;

/// Puntos del 1.º al 10.º. Desde el 11.º no se puntúa.
const POINTS_BY_POSITION: [u32; 10] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LeaderboardEntry {
    pub position: usize,
    pub driver_id: String,
    pub best_lap_ms: i64,
    pub points: u32,
}

/// La clasificación se calcula aquí y no con SQL porque el desempate y los
/// puntos son reglas del juego: deben poder probarse sin base de datos.
pub fn rank(mut laps: Vec<Lap>) -> Vec<LeaderboardEntry> {
    laps.sort_by_key(|lap| (lap.lap_ms, lap.recorded_at, lap.id));

    // Con las vueltas ya ordenadas, la primera de cada piloto es la mejor.
    let mut best: Vec<Lap> = Vec::new();
    let mut seen: HashSet<String> = HashSet::new();
    for lap in laps {
        if seen.insert(lap.driver_id.clone()) {
            best.push(lap);
        }
    }

    best.into_iter()
        .enumerate()
        .map(|(index, lap)| LeaderboardEntry {
            position: index + 1,
            driver_id: lap.driver_id,
            best_lap_ms: lap.lap_ms,
            points: POINTS_BY_POSITION.get(index).copied().unwrap_or(0),
        })
        .collect()
}
