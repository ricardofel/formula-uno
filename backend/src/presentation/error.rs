use axum::{
    Json,
    extract::rejection::{JsonRejection, QueryRejection},
    http::StatusCode,
    response::{IntoResponse, Response},
};
use serde_json::json;

use crate::business::{RaceError, RejectReason};

/// Error listo para enviarse. Todos los fallos pasan por aquí para que el móvil
/// encuentre siempre el mismo formato.
pub struct ApiError {
    status: StatusCode,
    code: &'static str,
    message: String,
}

impl ApiError {
    pub fn new(status: StatusCode, code: &'static str, message: impl Into<String>) -> Self {
        Self {
            status,
            code,
            message: message.into(),
        }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = json!({ "error": { "code": self.code, "message": self.message } });
        (self.status, Json(body)).into_response()
    }
}

/// Los textos forman parte del contrato HTTP; por eso no están en el dominio.
pub fn reason_code(reason: RejectReason) -> &'static str {
    match reason {
        RejectReason::Malformed => "malformed_lap",
        RejectReason::LapTooFast => "lap_too_fast",
        RejectReason::UnknownDriver => "unknown_driver",
        RejectReason::UnknownTrack => "unknown_track",
        RejectReason::IdConflict => "id_conflict",
    }
}

fn reason_message(reason: RejectReason) -> &'static str {
    match reason {
        RejectReason::Malformed => "La vuelta no tiene el formato esperado.",
        RejectReason::LapTooFast => "El tiempo es demasiado bajo para ser una vuelta real.",
        RejectReason::UnknownDriver => "El piloto no existe en el catálogo.",
        RejectReason::UnknownTrack => "El circuito no existe en el catálogo.",
        RejectReason::IdConflict => "Ya existe una vuelta con ese id y datos distintos.",
    }
}

impl From<RaceError> for ApiError {
    fn from(error: RaceError) -> Self {
        match error {
            RaceError::Rejected(reason) => {
                let status = match reason {
                    RejectReason::IdConflict => StatusCode::CONFLICT,
                    _ => StatusCode::UNPROCESSABLE_ENTITY,
                };
                Self::new(status, reason_code(reason), reason_message(reason))
            }
            RaceError::InvalidBatchSize => Self::new(
                StatusCode::UNPROCESSABLE_ENTITY,
                "invalid_batch_size",
                "El lote debe tener entre 1 y 500 vueltas.",
            ),
            RaceError::Repository(error) => {
                // El detalle va al registro; al cliente no le sirve y podría
                // revelar cómo está montado el servidor.
                tracing::error!(%error, "no se pudo acceder a los datos");
                Self::new(
                    StatusCode::INTERNAL_SERVER_ERROR,
                    "internal_error",
                    "Error interno del servidor.",
                )
            }
        }
    }
}

impl From<JsonRejection> for ApiError {
    fn from(rejection: JsonRejection) -> Self {
        Self::new(rejection.status(), "invalid_body", rejection.body_text())
    }
}

impl From<QueryRejection> for ApiError {
    fn from(rejection: QueryRejection) -> Self {
        Self::new(rejection.status(), "invalid_query", rejection.body_text())
    }
}
