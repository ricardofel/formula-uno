//! Acceso a PostgreSQL. Guarda y recupera; no decide qué vuelta es válida ni
//! cómo se puntúa.

mod pg_race_repository;

pub use pg_race_repository::PgRaceRepository;
