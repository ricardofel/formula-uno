import 'package:flutter/foundation.dart';

import '../data/race_api.dart';
import '../data/race_store.dart';
import '../domain/models.dart';
import 'leaderboard_builder.dart';
import 'sync_service.dart';

/// Estado de la clasificación. Lee siempre de SQLite; la red solo interviene en
/// [sync], y su resultado también pasa primero por SQLite.
class LeaderboardController extends ChangeNotifier {
  LeaderboardController(this._store, this._sync);

  final RaceStore _store;
  final SyncService _sync;

  Map<String, Driver> drivers = const {};
  List<Track> tracks = const [];
  String? trackId;
  List<LeaderboardRow> rows = const [];
  List<Lap> laps = const [];
  int pendingCount = 0;
  DateTime? lastSync;
  bool syncing = false;
  String? message;
  bool messageIsError = false;

  bool _disposed = false;

  Future<void> load() async {
    drivers = {for (final d in await _store.drivers()) d.id: d};
    tracks = await _store.tracks();
    await showTrack(tracks.first.id);
  }

  Future<void> showTrack(String id) {
    trackId = id;
    return refresh();
  }

  Future<void> refresh() async {
    final id = trackId;
    if (id == null) return;
    final official = await _store.officialLeaderboard(id);
    final localLaps = await _store.lapsByTrack(id);
    final pending = await _store.pendingCount();
    final synced = await _store.lastSync(id);
    // Se pudo cambiar de circuito mientras se leía.
    if (id != trackId) return;
    laps = localLaps;
    rows = buildLeaderboard(official, localLaps);
    pendingCount = pending;
    lastSync = synced;
    _notify();
  }

  Future<void> sync() async {
    if (syncing) return;
    syncing = true;
    message = null;
    _notify();
    try {
      final summary = await _sync.sync();
      messageIsError = false;
      message = switch (summary) {
        SyncSummary(synced: 0, rejected: 0) => 'Todo está al día.',
        SyncSummary(:final synced, rejected: 0) =>
          'Vueltas sincronizadas: $synced.',
        SyncSummary(:final synced, :final rejected) =>
          'Vueltas sincronizadas: $synced. Rechazadas: $rejected.',
      };
    } on ApiException catch (error) {
      messageIsError = true;
      message =
          '${error.message} Tus vueltas siguen guardadas en el teléfono; '
          'puedes reintentarlo cuando quieras.';
    } finally {
      syncing = false;
      await refresh();
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
