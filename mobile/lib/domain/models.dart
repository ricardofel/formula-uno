/// Tipos del dominio. No dependen de SQLite, de HTTP ni de la interfaz.
library;

class Driver {
  const Driver(this.id, this.name, this.team);

  final String id;
  final String name;
  final String team;
}

class Track {
  const Track(this.id, this.name);

  final String id;
  final String name;
}

enum SyncStatus { pending, synced, rejected }

class Lap {
  const Lap({
    required this.id,
    required this.driverId,
    required this.trackId,
    required this.lapMs,
    required this.recordedAt,
    this.status = SyncStatus.pending,
    this.rejectReason,
  });

  final String id;
  final String driverId;
  final String trackId;
  final int lapMs;
  final DateTime recordedAt;
  final SyncStatus status;
  final String? rejectReason;
}

/// Fila de la clasificación tal como la calculó el servidor.
class OfficialEntry {
  const OfficialEntry({
    required this.position,
    required this.driverId,
    required this.bestLapMs,
    required this.points,
  });

  final int position;
  final String driverId;
  final int bestLapMs;
  final int points;
}

/// Fila que se muestra. Es provisional si depende de una vuelta que la última
/// clasificación descargada todavía no incluye.
class LeaderboardRow {
  const LeaderboardRow({
    required this.position,
    required this.driverId,
    required this.bestLapMs,
    required this.points,
    required this.provisional,
  });

  final int position;
  final String driverId;
  final int bestLapMs;
  final int points;
  final bool provisional;
}

/// Respuesta del servidor para una vuelta enviada.
class LapResult {
  const LapResult(this.id, this.status, [this.rejectReason]);

  final String id;
  final SyncStatus status;
  final String? rejectReason;
}

class LeaderboardDownload {
  const LeaderboardDownload({
    required this.changed,
    required this.serverTime,
    required this.entries,
  });

  final bool changed;

  /// Se conserva como texto para devolverlo idéntico: es un marcador del
  /// servidor, no una fecha que el móvil deba interpretar.
  final String serverTime;
  final List<OfficialEntry> entries;
}
