use std::sync::Arc;

use chrono::{DateTime, Duration, Utc};

use super::{
    Catalog, Lap, LeaderboardEntry, NewLap, RaceError, RaceRepository, RejectReason,
    leaderboard::rank,
};

/// Una vuelta debe durar más que esto para ser creíble.
pub const MIN_LAP_MS_EXCLUSIVE: i64 = 40_000;
pub const MAX_BATCH_SIZE: usize = 500;

/// Margen de `server_time`. Cubre las vueltas que ya tienen `received_at` pero
/// todavía no eran visibles al consultar; sin él, el móvil no las vería nunca.
const SYNC_MARGIN_SECONDS: i64 = 5;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Recorded {
    Accepted,
    Duplicate,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BatchOutcome {
    Accepted,
    Duplicate,
    Rejected(RejectReason),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LeaderboardSnapshot {
    pub changed: bool,
    pub server_time: DateTime<Utc>,
    pub entries: Vec<LeaderboardEntry>,
}

#[derive(Clone)]
pub struct RaceService {
    repository: Arc<dyn RaceRepository>,
}

impl RaceService {
    pub fn new(repository: Arc<dyn RaceRepository>) -> Self {
        Self { repository }
    }

    pub async fn record_lap(&self, lap: NewLap) -> Result<Recorded, RaceError> {
        let catalog = self.repository.catalog().await?;
        self.record_with(&catalog, lap).await
    }

    /// Devuelve un resultado por elemento y en el mismo orden. `None` representa
    /// un elemento que no se pudo interpretar como vuelta: cuenta para el tamaño
    /// del lote y se rechaza sin afectar a los demás.
    ///
    /// Un fallo del almacén sí interrumpe el lote. Es seguro, porque el móvil lo
    /// reenvía entero y las vueltas ya guardadas vuelven como duplicadas.
    pub async fn record_batch(
        &self,
        laps: Vec<Option<NewLap>>,
    ) -> Result<Vec<BatchOutcome>, RaceError> {
        if laps.is_empty() || laps.len() > MAX_BATCH_SIZE {
            return Err(RaceError::InvalidBatchSize);
        }

        let catalog = self.repository.catalog().await?;
        let mut outcomes = Vec::with_capacity(laps.len());
        for lap in laps {
            let outcome = match lap {
                None => BatchOutcome::Rejected(RejectReason::Malformed),
                Some(lap) => match self.record_with(&catalog, lap).await {
                    Ok(Recorded::Accepted) => BatchOutcome::Accepted,
                    Ok(Recorded::Duplicate) => BatchOutcome::Duplicate,
                    Err(RaceError::Rejected(reason)) => BatchOutcome::Rejected(reason),
                    Err(error) => return Err(error),
                },
            };
            outcomes.push(outcome);
        }
        Ok(outcomes)
    }

    pub async fn leaderboard(
        &self,
        track_id: &str,
        updated_after: Option<DateTime<Utc>>,
    ) -> Result<LeaderboardSnapshot, RaceError> {
        // Se toma antes de consultar: una vuelta que llegue durante la consulta
        // tendrá un `received_at` posterior y saldrá en la próxima sincronización.
        let server_time = Utc::now() - Duration::seconds(SYNC_MARGIN_SECONDS);

        if !self
            .repository
            .catalog()
            .await?
            .track_ids
            .contains(track_id)
        {
            return Err(RaceError::Rejected(RejectReason::UnknownTrack));
        }

        let changed = match updated_after {
            None => true,
            Some(instant) => {
                self.repository
                    .has_laps_received_after(track_id, instant)
                    .await?
            }
        };
        let entries = if changed {
            rank(self.repository.laps_by_track(track_id).await?)
        } else {
            Vec::new()
        };

        Ok(LeaderboardSnapshot {
            changed,
            server_time,
            entries,
        })
    }

    async fn record_with(&self, catalog: &Catalog, new: NewLap) -> Result<Recorded, RaceError> {
        validate(catalog, &new).map_err(RaceError::Rejected)?;

        let lap = Lap::receive(new, Utc::now());
        if self.repository.insert_if_absent(&lap).await? {
            return Ok(Recorded::Accepted);
        }

        match self.repository.find_lap(lap.id).await? {
            Some(stored) if stored.same_submission(&lap) => Ok(Recorded::Duplicate),
            _ => Err(RaceError::Rejected(RejectReason::IdConflict)),
        }
    }
}

fn validate(catalog: &Catalog, lap: &NewLap) -> Result<(), RejectReason> {
    if lap.lap_ms <= MIN_LAP_MS_EXCLUSIVE {
        return Err(RejectReason::LapTooFast);
    }
    if !catalog.driver_ids.contains(&lap.driver_id) {
        return Err(RejectReason::UnknownDriver);
    }
    if !catalog.track_ids.contains(&lap.track_id) {
        return Err(RejectReason::UnknownTrack);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use chrono::TimeZone;
    use uuid::Uuid;

    use super::*;
    use crate::business::in_memory::InMemoryRaceRepository;

    const TRACK: &str = "trk-costa";

    fn service() -> RaceService {
        RaceService::new(Arc::new(InMemoryRaceRepository::default()))
    }

    fn lap(driver: usize, lap_ms: i64) -> NewLap {
        NewLap {
            id: Uuid::new_v4(),
            driver_id: format!("drv-{driver:02}"),
            track_id: TRACK.into(),
            lap_ms,
            recorded_at: Utc.with_ymd_and_hms(2026, 1, 1, 12, 0, 0).unwrap(),
        }
    }

    async fn entries(service: &RaceService) -> Vec<LeaderboardEntry> {
        service.leaderboard(TRACK, None).await.unwrap().entries
    }

    fn assert_rejected(result: Result<Recorded, RaceError>, expected: RejectReason) {
        match result {
            Err(RaceError::Rejected(reason)) => assert_eq!(reason, expected),
            other => panic!("se esperaba {expected:?} y llegó {other:?}"),
        }
    }

    #[tokio::test]
    async fn lap_ms_limit_is_exclusive() {
        let service = service();
        assert_rejected(
            service.record_lap(lap(1, 40_000)).await,
            RejectReason::LapTooFast,
        );
        assert_eq!(
            service.record_lap(lap(1, 40_001)).await.unwrap(),
            Recorded::Accepted
        );
    }

    #[tokio::test]
    async fn driver_and_track_must_exist() {
        let service = service();
        assert_rejected(
            service.record_lap(lap(99, 70_000)).await,
            RejectReason::UnknownDriver,
        );
        let elsewhere = NewLap {
            track_id: "trk-nada".into(),
            ..lap(1, 70_000)
        };
        assert_rejected(
            service.record_lap(elsewhere).await,
            RejectReason::UnknownTrack,
        );
    }

    #[tokio::test]
    async fn identical_resend_is_duplicate_and_is_not_stored_twice() {
        let service = service();
        let lap = lap(1, 70_000);
        assert_eq!(
            service.record_lap(lap.clone()).await.unwrap(),
            Recorded::Accepted
        );
        assert_eq!(service.record_lap(lap).await.unwrap(), Recorded::Duplicate);
        assert_eq!(entries(&service).await.len(), 1);
    }

    #[tokio::test]
    async fn resend_with_nanoseconds_is_still_a_duplicate() {
        let service = service();
        let mut lap = lap(1, 70_000);
        lap.recorded_at += Duration::nanoseconds(123_456_789);
        service.record_lap(lap.clone()).await.unwrap();
        assert_eq!(service.record_lap(lap).await.unwrap(), Recorded::Duplicate);
    }

    #[tokio::test]
    async fn same_id_with_other_data_conflicts_and_keeps_the_original() {
        let service = service();
        let original = lap(1, 70_000);
        let altered = NewLap {
            lap_ms: 60_000,
            ..original.clone()
        };
        service.record_lap(original).await.unwrap();
        assert_rejected(service.record_lap(altered).await, RejectReason::IdConflict);
        assert_eq!(entries(&service).await[0].best_lap_ms, 70_000);
    }

    #[tokio::test]
    async fn batch_reports_one_result_per_lap() {
        let service = service();
        let valid = lap(1, 70_000);
        let outcomes = service
            .record_batch(vec![
                Some(valid.clone()),
                Some(valid),
                Some(lap(2, 1_000)),
                None,
                Some(lap(3, 71_000)),
            ])
            .await
            .unwrap();
        assert_eq!(
            outcomes,
            vec![
                BatchOutcome::Accepted,
                BatchOutcome::Duplicate,
                BatchOutcome::Rejected(RejectReason::LapTooFast),
                BatchOutcome::Rejected(RejectReason::Malformed),
                BatchOutcome::Accepted,
            ]
        );
        assert_eq!(entries(&service).await.len(), 2);
    }

    #[tokio::test]
    async fn batch_size_goes_from_1_to_500() {
        let service = service();
        let batch = |size: usize| (0..size).map(|_| Some(lap(1, 70_000))).collect();
        for size in [0, 501] {
            assert!(matches!(
                service.record_batch(batch(size)).await,
                Err(RaceError::InvalidBatchSize)
            ));
        }
        assert_eq!(service.record_batch(batch(500)).await.unwrap().len(), 500);
    }

    #[tokio::test]
    async fn only_the_best_lap_of_each_driver_counts() {
        let service = service();
        for (driver, ms) in [(1, 80_000), (1, 70_000), (2, 75_000), (1, 90_000)] {
            service.record_lap(lap(driver, ms)).await.unwrap();
        }
        let summary: Vec<_> = entries(&service)
            .await
            .into_iter()
            .map(|e| (e.position, e.driver_id, e.best_lap_ms))
            .collect();
        assert_eq!(
            summary,
            vec![(1, "drv-01".into(), 70_000), (2, "drv-02".into(), 75_000)]
        );
    }

    #[tokio::test]
    async fn ties_break_by_recorded_at_and_then_by_id() {
        let service = service();
        let mut late = lap(1, 70_000);
        late.recorded_at += Duration::seconds(1);
        let mut high_id = lap(2, 70_000);
        high_id.id = Uuid::from_u128(2);
        let mut low_id = lap(3, 70_000);
        low_id.id = Uuid::from_u128(1);
        for lap in [late, high_id, low_id] {
            service.record_lap(lap).await.unwrap();
        }
        let order: Vec<_> = entries(&service)
            .await
            .into_iter()
            .map(|e| e.driver_id)
            .collect();
        assert_eq!(order, ["drv-03", "drv-02", "drv-01"]);
    }

    #[tokio::test]
    async fn points_follow_the_position_and_stop_at_the_eleventh() {
        let service = service();
        for driver in 1..=12 {
            let ms = 70_000 + driver as i64;
            service.record_lap(lap(driver, ms)).await.unwrap();
        }
        let points: Vec<_> = entries(&service).await.iter().map(|e| e.points).collect();
        assert_eq!(points, [25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0, 0]);
    }

    #[tokio::test]
    async fn leaderboard_is_complete_when_changed_and_empty_when_not() {
        let service = service();
        let before = Utc::now() - Duration::seconds(1);
        service.record_lap(lap(1, 70_000)).await.unwrap();
        service.record_lap(lap(2, 71_000)).await.unwrap();

        let changed = service.leaderboard(TRACK, Some(before)).await.unwrap();
        assert!(changed.changed);
        assert_eq!(changed.entries.len(), 2);

        let later = Utc::now() + Duration::seconds(1);
        let same = service.leaderboard(TRACK, Some(later)).await.unwrap();
        assert!(!same.changed);
        assert!(same.entries.is_empty());
    }

    #[tokio::test]
    async fn server_time_keeps_a_margin_before_now() {
        let snapshot = service().leaderboard(TRACK, None).await.unwrap();
        assert!(snapshot.server_time <= Utc::now() - Duration::seconds(SYNC_MARGIN_SECONDS));
    }
}
