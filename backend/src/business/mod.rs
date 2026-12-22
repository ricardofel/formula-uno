//! Reglas del juego. Esta capa no sabe que existen HTTP ni PostgreSQL: así las
//! reglas se prueban en memoria y no cambian si cambia el transporte o la base.

mod error;
mod leaderboard;
mod model;
mod repository;
mod service;

#[cfg(test)]
pub mod in_memory;

pub use error::{RaceError, RejectReason, RepositoryError};
pub use leaderboard::LeaderboardEntry;
pub use model::{Catalog, Lap, NewLap};
pub use repository::RaceRepository;
pub use service::{BatchOutcome, LeaderboardSnapshot, RaceService, Recorded};
