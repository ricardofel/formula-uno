use axum::{
    Json, Router,
    extract::{
        Query, State,
        rejection::{JsonRejection, QueryRejection},
    },
    http::StatusCode,
    routing::{get, post},
};
use serde_json::Value;

use crate::business::{BatchOutcome, NewLap, RaceService, Recorded};

use super::{
    dto::{
        BatchRequest, BatchResponse, LapRequest, LapResult, LeaderboardQuery, LeaderboardResponse,
    },
    error::ApiError,
};

pub fn router(service: RaceService) -> Router {
    Router::new()
        .route("/laps", post(record_lap))
        .route("/sync/batch", post(sync_batch))
        .route("/leaderboard", get(leaderboard))
        .fallback(not_found)
        .method_not_allowed_fallback(method_not_allowed)
        .with_state(service)
}

async fn record_lap(
    State(service): State<RaceService>,
    body: Result<Json<LapRequest>, JsonRejection>,
) -> Result<(StatusCode, Json<LapResult>), ApiError> {
    let lap = NewLap::from(body?.0);
    let id = Value::String(lap.id.to_string());
    let (status, outcome) = match service.record_lap(lap).await? {
        Recorded::Accepted => (StatusCode::CREATED, BatchOutcome::Accepted),
        Recorded::Duplicate => (StatusCode::OK, BatchOutcome::Duplicate),
    };
    Ok((status, Json(LapResult::new(id, outcome))))
}

async fn sync_batch(
    State(service): State<RaceService>,
    body: Result<Json<BatchRequest>, JsonRejection>,
) -> Result<Json<BatchResponse>, ApiError> {
    let (ids, laps): (Vec<Value>, Vec<Option<NewLap>>) = body?
        .0
        .laps
        .into_iter()
        .map(|raw| {
            let id = raw.get("id").cloned().unwrap_or(Value::Null);
            let lap = serde_json::from_value::<LapRequest>(raw).ok();
            (id, lap.map(NewLap::from))
        })
        .unzip();

    let outcomes = service.record_batch(laps).await?;
    let results = ids
        .into_iter()
        .zip(outcomes)
        .map(|(id, outcome)| LapResult::new(id, outcome))
        .collect();
    Ok(Json(BatchResponse { results }))
}

async fn leaderboard(
    State(service): State<RaceService>,
    query: Result<Query<LeaderboardQuery>, QueryRejection>,
) -> Result<Json<LeaderboardResponse>, ApiError> {
    let Query(query) = query?;
    let snapshot = service
        .leaderboard(&query.track_id, query.updated_after)
        .await?;
    Ok(Json(LeaderboardResponse::new(query.track_id, snapshot)))
}

async fn not_found() -> ApiError {
    ApiError::new(StatusCode::NOT_FOUND, "not_found", "La ruta no existe.")
}

async fn method_not_allowed() -> ApiError {
    ApiError::new(
        StatusCode::METHOD_NOT_ALLOWED,
        "method_not_allowed",
        "La ruta no admite ese método.",
    )
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use axum::{body::Body, http::Request};
    use http_body_util::BodyExt;
    use serde_json::json;
    use tower::ServiceExt;

    use super::*;
    use crate::business::in_memory::InMemoryRaceRepository;

    const ID: &str = "3f2b8c1e-5a44-4c0e-9d57-0c1f6a2b7e10";

    fn app() -> Router {
        router(RaceService::new(
            Arc::new(InMemoryRaceRepository::default()),
        ))
    }

    fn lap(id: &str, lap_ms: i64) -> Value {
        json!({ "id": id, "driver_id": "drv-01", "track_id": "trk-costa",
                "lap_ms": lap_ms, "recorded_at": "2026-01-01T12:00:00Z" })
    }

    async fn send(app: &Router, method: &str, uri: &str, body: String) -> (StatusCode, Value) {
        let request = Request::builder()
            .method(method)
            .uri(uri)
            .header("content-type", "application/json")
            .body(Body::from(body))
            .unwrap();
        let response = app.clone().oneshot(request).await.unwrap();
        let status = response.status();
        let bytes = response.into_body().collect().await.unwrap().to_bytes();
        (status, serde_json::from_slice(&bytes).unwrap())
    }

    #[tokio::test]
    async fn laps_use_the_documented_status_codes() {
        let app = app();
        let cases = [
            (lap(ID, 70_000), StatusCode::CREATED),
            (lap(ID, 70_000), StatusCode::OK),
            (lap(ID, 71_000), StatusCode::CONFLICT),
            (lap(ID, 40_000), StatusCode::UNPROCESSABLE_ENTITY),
        ];
        for (body, expected) in cases {
            let (status, _) = send(&app, "POST", "/laps", body.to_string()).await;
            assert_eq!(status, expected);
        }
    }

    #[tokio::test]
    async fn one_malformed_lap_does_not_cancel_the_batch() {
        let body = json!({ "laps": [lap(ID, 70_000), { "id": "roto" }, lap(ID, 70_000)] });
        let (status, response) = send(&app(), "POST", "/sync/batch", body.to_string()).await;
        assert_eq!(status, StatusCode::OK);
        assert_eq!(
            response,
            json!({ "results": [
                { "id": ID, "status": "accepted" },
                { "id": "roto", "status": "rejected", "reason": "malformed_lap" },
                { "id": ID, "status": "duplicate" },
            ] })
        );
    }

    #[tokio::test]
    async fn leaderboard_reports_changes() {
        let app = app();
        send(&app, "POST", "/laps", lap(ID, 70_000).to_string()).await;

        let (_, full) = send(
            &app,
            "GET",
            "/leaderboard?track_id=trk-costa",
            String::new(),
        )
        .await;
        assert_eq!(full["changed"], true);
        assert_eq!(
            full["entries"],
            json!([{ "position": 1, "driver_id": "drv-01", "best_lap_ms": 70_000, "points": 25 }])
        );

        let uri = "/leaderboard?track_id=trk-costa&updated_after=2999-01-01T00:00:00Z";
        let (_, same) = send(&app, "GET", uri, String::new()).await;
        assert_eq!(same["changed"], false);
        assert_eq!(same["entries"], json!([]));
    }

    #[tokio::test]
    async fn every_error_has_the_same_shape() {
        let app = app();
        let cases = [
            ("POST", "/laps", "{", 400),
            ("POST", "/laps", "{}", 422),
            ("POST", "/sync/batch", r#"{"laps":[]}"#, 422),
            ("GET", "/leaderboard", "", 400),
            ("GET", "/leaderboard?track_id=nada", "", 422),
            ("GET", "/nada", "", 404),
            ("GET", "/laps", "", 405),
        ];
        for (method, uri, body, expected) in cases {
            let (status, response) = send(&app, method, uri, body.into()).await;
            assert_eq!(status.as_u16(), expected, "{method} {uri}");
            assert!(response["error"]["code"].is_string(), "{method} {uri}");
            assert!(response["error"]["message"].is_string(), "{method} {uri}");
        }
    }
}
