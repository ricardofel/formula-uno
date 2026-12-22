//! Traduce entre HTTP y el dominio. Aquí se decide el formato y el código de
//! estado de cada respuesta, nunca si una vuelta es válida.

mod dto;
mod error;
mod handlers;

pub use handlers::router;
