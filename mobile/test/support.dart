import 'package:formula_uno/data/race_store.dart';
import 'package:formula_uno/domain/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

Future<RaceStore> openStore([String path = inMemoryDatabasePath]) {
  sqfliteFfiInit();
  return RaceStore.open(databaseFactoryFfiNoIsolate, path);
}

Lap newLap({
  String? id,
  String driver = 'drv-01',
  String track = 'trk-costa',
  int ms = 70000,
  DateTime? at,
  SyncStatus status = SyncStatus.pending,
}) => Lap(
  id: id ?? const Uuid().v4(),
  driverId: driver,
  trackId: track,
  lapMs: ms,
  recordedAt: at ?? DateTime.utc(2026, 1, 1, 12),
  status: status,
);
