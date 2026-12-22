import '../domain/models.dart';

/// Puntos del 1.º al 10.º. El servidor manda; esta copia solo sirve para estimar
/// las posiciones provisionales sin conexión.
const _points = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

/// Combina la última clasificación descargada con las vueltas de este móvil.
///
/// Se incluyen también las ya enviadas, no solo las pendientes: si la conexión se
/// corta entre el envío y la descarga, una vuelta queda `synced` sin aparecer
/// todavía en la clasificación descargada y desaparecería de la pantalla. Cuando
/// la descarga ya la incluye no mejora a nadie, así que no cambia nada.
List<LeaderboardRow> buildLeaderboard(
  List<OfficialEntry> official,
  List<Lap> localLaps,
) {
  final best = <String, _Candidate>{
    for (final entry in official)
      entry.driverId: _Candidate(
        entry.bestLapMs,
        officialPosition: entry.position,
      ),
  };

  final laps = localLaps.where((l) => l.status != SyncStatus.rejected).toList()
    ..sort((a, b) {
      final byTime = a.recordedAt.compareTo(b.recordedAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  for (final (index, lap) in laps.indexed) {
    final current = best[lap.driverId];
    if (current == null || lap.lapMs < current.lapMs) {
      best[lap.driverId] = _Candidate(lap.lapMs, localOrder: index);
    }
  }

  final ranking = best.entries.toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  return [
    for (final (index, MapEntry(key: driverId, value: candidate))
        in ranking.indexed)
      LeaderboardRow(
        position: index + 1,
        driverId: driverId,
        bestLapMs: candidate.lapMs,
        points: index < _points.length ? _points[index] : 0,
        provisional: candidate.officialPosition == null,
      ),
  ];
}

class _Candidate implements Comparable<_Candidate> {
  const _Candidate(this.lapMs, {this.officialPosition, this.localOrder = 0});

  final int lapMs;
  final int? officialPosition;
  final int localOrder;

  /// En un empate van antes las filas oficiales: su orden ya lo decidió el
  /// servidor, que conoce la fecha de todas las vueltas.
  @override
  int compareTo(_Candidate other) {
    final byTime = lapMs.compareTo(other.lapMs);
    if (byTime != 0) return byTime;
    return switch ((officialPosition, other.officialPosition)) {
      (final a?, final b?) => a.compareTo(b),
      (_?, null) => -1,
      (null, _?) => 1,
      (null, null) => localOrder.compareTo(other.localOrder),
    };
  }
}
