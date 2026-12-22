import 'package:sqflite/sqflite.dart';

import '../domain/models.dart';
import 'catalog.dart';

/// Único punto con SQL. SQLite es la fuente de verdad de la app: la interfaz lee
/// siempre de aquí y la red solo sirve para actualizarla.
class RaceStore {
  RaceStore(this._db);

  final Database _db;

  static Future<RaceStore> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 1, onCreate: _create),
    );
    return RaceStore(db);
  }

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch()
      ..execute(
        'CREATE TABLE drivers (id TEXT PRIMARY KEY, name TEXT NOT NULL, team TEXT NOT NULL)',
      )
      ..execute('CREATE TABLE tracks (id TEXT PRIMARY KEY, name TEXT NOT NULL)')
      ..execute('''
        CREATE TABLE laps (
          id TEXT PRIMARY KEY,
          driver_id TEXT NOT NULL,
          track_id TEXT NOT NULL,
          lap_ms INTEGER NOT NULL,
          recorded_at TEXT NOT NULL,
          sync_status TEXT NOT NULL DEFAULT 'pending'
            CHECK (sync_status IN ('pending', 'synced', 'rejected')),
          reject_reason TEXT
        )''')
      ..execute('CREATE INDEX laps_status_idx ON laps (sync_status)')
      ..execute('''
        CREATE TABLE leaderboard (
          track_id TEXT NOT NULL,
          driver_id TEXT NOT NULL,
          position INTEGER NOT NULL,
          best_lap_ms INTEGER NOT NULL,
          points INTEGER NOT NULL,
          PRIMARY KEY (track_id, driver_id)
        )''')
      ..execute('''
        CREATE TABLE sync_state (
          track_id TEXT PRIMARY KEY,
          server_time TEXT NOT NULL,
          synced_at TEXT NOT NULL
        )''');
    for (final d in initialDrivers) {
      batch.insert('drivers', {'id': d.id, 'name': d.name, 'team': d.team});
    }
    for (final t in initialTracks) {
      batch.insert('tracks', {'id': t.id, 'name': t.name});
    }
    await batch.commit(noResult: true);
  }

  Future<void> close() => _db.close();

  Future<List<Driver>> drivers() async {
    final rows = await _db.query('drivers', orderBy: 'id');
    return [
      for (final r in rows)
        Driver(r['id']! as String, r['name']! as String, r['team']! as String),
    ];
  }

  Future<List<Track>> tracks() async {
    final rows = await _db.query('tracks', orderBy: 'rowid');
    return [
      for (final r in rows) Track(r['id']! as String, r['name']! as String),
    ];
  }

  Future<void> insertLap(Lap lap) => _db.insert('laps', {
    'id': lap.id,
    'driver_id': lap.driverId,
    'track_id': lap.trackId,
    'lap_ms': lap.lapMs,
    'recorded_at': lap.recordedAt.toUtc().toIso8601String(),
    'sync_status': lap.status.name,
    'reject_reason': lap.rejectReason,
  });

  Future<List<Lap>> pendingLaps() async {
    final rows = await _db.query(
      'laps',
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.pending.name],
      orderBy: 'recorded_at, id',
    );
    return rows.map(_lap).toList();
  }

  Future<List<Lap>> lapsByTrack(String trackId) async {
    final rows = await _db.query(
      'laps',
      where: 'track_id = ?',
      whereArgs: [trackId],
      orderBy: 'recorded_at DESC, id',
    );
    return rows.map(_lap).toList();
  }

  Future<int> pendingCount() async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS total FROM laps WHERE sync_status = ?',
      [SyncStatus.pending.name],
    );
    return rows.first['total']! as int;
  }

  Future<void> applyResults(List<LapResult> results) async {
    final batch = _db.batch();
    for (final result in results) {
      batch.update(
        'laps',
        {
          'sync_status': result.status.name,
          'reject_reason': result.rejectReason,
        },
        where: 'id = ?',
        whereArgs: [result.id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<OfficialEntry>> officialLeaderboard(String trackId) async {
    final rows = await _db.query(
      'leaderboard',
      where: 'track_id = ?',
      whereArgs: [trackId],
      orderBy: 'position',
    );
    return [
      for (final r in rows)
        OfficialEntry(
          position: r['position']! as int,
          driverId: r['driver_id']! as String,
          bestLapMs: r['best_lap_ms']! as int,
          points: r['points']! as int,
        ),
    ];
  }

  Future<String?> serverTime(String trackId) async {
    final rows = await _db.query(
      'sync_state',
      columns: ['server_time'],
      where: 'track_id = ?',
      whereArgs: [trackId],
    );
    return rows.isEmpty ? null : rows.first['server_time']! as String;
  }

  Future<DateTime?> lastSync(String trackId) async {
    final rows = await _db.query(
      'sync_state',
      columns: ['synced_at'],
      where: 'track_id = ?',
      whereArgs: [trackId],
    );
    return rows.isEmpty
        ? null
        : DateTime.parse(rows.first['synced_at']! as String);
  }

  /// La clasificación y su `server_time` van en la misma transacción. Si solo se
  /// guardara el segundo, la siguiente descarga diría «sin cambios» y las filas
  /// que faltan no llegarían nunca.
  Future<void> saveLeaderboard(
    String trackId,
    LeaderboardDownload download,
    DateTime syncedAt,
  ) => _db.transaction((txn) async {
    if (download.changed) {
      await txn.delete(
        'leaderboard',
        where: 'track_id = ?',
        whereArgs: [trackId],
      );
      for (final entry in download.entries) {
        await txn.insert('leaderboard', {
          'track_id': trackId,
          'driver_id': entry.driverId,
          'position': entry.position,
          'best_lap_ms': entry.bestLapMs,
          'points': entry.points,
        });
      }
    }
    await txn.insert('sync_state', {
      'track_id': trackId,
      'server_time': download.serverTime,
      'synced_at': syncedAt.toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  static Lap _lap(Map<String, Object?> row) => Lap(
    id: row['id']! as String,
    driverId: row['driver_id']! as String,
    trackId: row['track_id']! as String,
    lapMs: row['lap_ms']! as int,
    recordedAt: DateTime.parse(row['recorded_at']! as String),
    status: SyncStatus.values.byName(row['sync_status']! as String),
    rejectReason: row['reject_reason'] as String?,
  );
}
