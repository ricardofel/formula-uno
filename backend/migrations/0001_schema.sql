CREATE TABLE drivers (
    id   TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    team TEXT NOT NULL
);

CREATE TABLE tracks (
    id   TEXT PRIMARY KEY,
    name TEXT NOT NULL
);

CREATE TABLE laps (
    id          UUID PRIMARY KEY,
    driver_id   TEXT        NOT NULL REFERENCES drivers (id),
    track_id    TEXT        NOT NULL REFERENCES tracks (id),
    lap_ms      BIGINT      NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL,
    received_at TIMESTAMPTZ NOT NULL
);

-- La consulta más frecuente es «¿hay vueltas nuevas en este circuito?».
CREATE INDEX laps_track_received_idx ON laps (track_id, received_at);
