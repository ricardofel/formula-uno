use std::{error::Error, fmt};

/// Motivo por el que una vuelta concreta no se acepta.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RejectReason {
    Malformed,
    LapTooFast,
    UnknownDriver,
    UnknownTrack,
    IdConflict,
}

/// Fallo del almacén. Es opaco a propósito: el negocio no puede decidir nada
/// según el tipo de base de datos.
#[derive(Debug)]
pub struct RepositoryError(Box<dyn Error + Send + Sync>);

impl RepositoryError {
    pub fn new(source: impl Into<Box<dyn Error + Send + Sync>>) -> Self {
        Self(source.into())
    }
}

impl fmt::Display for RepositoryError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "fallo del almacén: {}", self.0)
    }
}

impl Error for RepositoryError {}

/// Errores del dominio. No llevan códigos HTTP: traducirlos es trabajo de
/// `presentation`.
#[derive(Debug)]
pub enum RaceError {
    Rejected(RejectReason),
    InvalidBatchSize,
    Repository(RepositoryError),
}

impl From<RepositoryError> for RaceError {
    fn from(error: RepositoryError) -> Self {
        Self::Repository(error)
    }
}
