import 'dart:math';

import '../data/race_api.dart';
import '../data/race_store.dart';
import '../domain/models.dart';

class SyncSummary {
  const SyncSummary({required this.synced, required this.rejected});

  final int synced;
  final int rejected;
}

/// Envía las vueltas pendientes y descarga las clasificaciones.
///
/// Repetirla siempre es seguro: cada vuelta conserva su `id`, y si la respuesta
/// se pierde después de guardarse, el servidor contesta `duplicate` al reintento.
class SyncService {
  SyncService(this._store, this._api);

  static const _batchSize = 500;

  final RaceStore _store;
  final RaceApi _api;

  Future<SyncSummary> sync() async {
    final pending = await _store.pendingLaps();
    var synced = 0;
    var rejected = 0;

    for (var start = 0; start < pending.length; start += _batchSize) {
      final group = pending.sublist(
        start,
        min(start + _batchSize, pending.length),
      );
      final results = await _api.sendBatch(group);
      // Se guarda grupo a grupo: si falla el siguiente, lo enviado no se repite.
      await _store.applyResults(results);
      for (final result in results) {
        result.status == SyncStatus.rejected ? rejected++ : synced++;
      }
    }

    for (final track in await _store.tracks()) {
      final download = await _api.fetchLeaderboard(
        track.id,
        await _store.serverTime(track.id),
      );
      await _store.saveLeaderboard(track.id, download, DateTime.now());
    }

    return SyncSummary(synced: synced, rejected: rejected);
  }
}
