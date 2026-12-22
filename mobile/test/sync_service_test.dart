import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/data/race_api.dart';
import 'package:formula_uno/data/race_store.dart';
import 'package:formula_uno/domain/models.dart';
import 'package:formula_uno/logic/leaderboard_controller.dart';
import 'package:formula_uno/logic/sync_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

/// Servidor simulado que recuerda los `id`, como el real.
class FakeServer {
  final stored = <String>{};
  final batchSizes = <int>[];
  final leaderboardQueries = <Map<String, String>>[];

  /// `id` → motivo de las vueltas que debe rechazar.
  final rejections = <String, String>{};
  bool offline = false;
  bool loseNextBatchResponse = false;
  bool failLeaderboard = false;
  bool changed = true;

  late final client = MockClient((request) async {
    if (offline) throw http.ClientException('sin red');

    if (request.url.path == '/sync/batch') {
      final laps = (jsonDecode(request.body) as Map)['laps'] as List;
      batchSizes.add(laps.length);
      final results = [for (final lap in laps) _receive(lap['id'] as String)];
      if (loseNextBatchResponse) {
        loseNextBatchResponse = false;
        throw http.ClientException('conexión cortada');
      }
      return _json({'results': results});
    }

    if (failLeaderboard) return http.Response('', 500);
    leaderboardQueries.add(request.url.queryParameters);
    return _json({
      'track_id': request.url.queryParameters['track_id'],
      'changed': changed,
      'server_time': '2026-01-01T12:00:00.123456789Z',
      'entries': [
        if (changed)
          {
            'position': 1,
            'driver_id': 'drv-05',
            'best_lap_ms': 65000,
            'points': 25,
          },
      ],
    });
  });

  Map<String, String> _receive(String id) {
    final reason = rejections[id];
    if (reason != null) {
      return {'id': id, 'status': 'rejected', 'reason': reason};
    }
    return {'id': id, 'status': stored.add(id) ? 'accepted' : 'duplicate'};
  }

  static http.Response _json(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  late RaceStore store;
  late FakeServer server;
  late SyncService service;

  setUp(() async {
    store = await openStore();
    server = FakeServer();
    service = SyncService(store, RaceApi('http://servidor', server.client));
  });

  tearDown(() => store.close());

  Future<Map<String, Lap>> laps() async => {
    for (final lap in await store.lapsByTrack('trk-costa')) lap.id: lap,
  };

  test('éxito: marca las vueltas y guarda la clasificación', () async {
    await store.insertLap(newLap(id: 'a'));
    await store.insertLap(newLap(id: 'b'));

    final summary = await service.sync();

    expect((summary.synced, summary.rejected), (2, 0));
    expect(await store.pendingCount(), 0);
    expect(
      (await store.officialLeaderboard('trk-costa')).single.driverId,
      'drv-05',
    );
    expect(server.leaderboardQueries, hasLength(3));
    expect(server.leaderboardQueries.first, isNot(contains('updated_after')));
  });

  test('devuelve el server_time intacto como updated_after', () async {
    await service.sync();
    server.leaderboardQueries.clear();
    await service.sync();
    expect(
      server.leaderboardQueries.first['updated_after'],
      '2026-01-01T12:00:00.123456789Z',
    );
  });

  test('sin cambios conserva la clasificación guardada', () async {
    await service.sync();
    server.changed = false;
    await service.sync();
    expect(await store.officialLeaderboard('trk-costa'), hasLength(1));
  });

  test('rechazo parcial: guarda el motivo y sincroniza el resto', () async {
    await store.insertLap(newLap(id: 'buena'));
    await store.insertLap(newLap(id: 'mala'));
    server.rejections['mala'] = 'lap_too_fast';

    final summary = await service.sync();

    expect((summary.synced, summary.rejected), (1, 1));
    final saved = await laps();
    expect(saved['buena']!.status, SyncStatus.synced);
    expect(saved['mala']!.status, SyncStatus.rejected);
    expect(saved['mala']!.rejectReason, 'lap_too_fast');
  });

  test('fallo de red: siguen pendientes y el mensaje es claro', () async {
    await store.insertLap(newLap(id: 'a'));
    server.offline = true;
    final controller = LeaderboardController(store, service);
    await controller.load();

    await controller.sync();

    expect(controller.messageIsError, isTrue);
    expect(controller.message, contains('No hay conexión'));
    expect(controller.syncing, isFalse);
    expect(controller.pendingCount, 1);
  });

  test('si se pierde la respuesta, reintentar no duplica', () async {
    await store.insertLap(newLap(id: 'a'));
    server.loseNextBatchResponse = true;

    await expectLater(service.sync(), throwsA(isA<ApiException>()));
    expect(await store.pendingCount(), 1);

    await service.sync();
    expect(await store.pendingCount(), 0);
    expect(server.stored, {'a'});
  });

  test('si falla la descarga, la vuelta enviada sigue a la vista', () async {
    await store.insertLap(newLap(id: 'a'));
    server.failLeaderboard = true;
    final controller = LeaderboardController(store, service);
    await controller.load();

    await controller.sync();

    expect(controller.pendingCount, 0);
    expect(controller.rows.single.provisional, isTrue);
  });

  test('envía grupos de hasta 500', () async {
    for (var i = 0; i < 501; i++) {
      await store.insertLap(newLap());
    }
    await service.sync();
    expect(server.batchSizes, [500, 1]);
    expect(await store.pendingCount(), 0);
  });
}
