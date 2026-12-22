import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/data/race_api.dart';
import 'package:formula_uno/logic/leaderboard_controller.dart';
import 'package:formula_uno/logic/simulation_controller.dart';
import 'package:formula_uno/logic/sync_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

/// URL de una API real, para la prueba de extremo a extremo:
/// flutter test --dart-define=E2E_API_URL=http://localhost:8080
const e2eUrl = String.fromEnvironment('E2E_API_URL');

void main() {
  late Directory folder;
  late String path;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('formula_uno');
    path = p.join(folder.path, 'test.db');
  });

  tearDown(() => folder.deleteSync(recursive: true));

  /// Registra tres vueltas de tres pilotos y cierra la base, como al salir.
  Future<void> recordThreeLapsAndClose() async {
    final store = await openStore(path);
    for (final driver in ['drv-01', 'drv-02', 'drv-03']) {
      final saved = Completer<void>();
      final simulation = SimulationController(
        store,
        duration: const Duration(milliseconds: 50),
        onLapSaved: (_) async => saved.complete(),
      );
      await simulation.load();
      simulation
        ..selectDriver(driver)
        ..start();
      await saved.future;
      expect(simulation.lastLap!.lapMs, inInclusiveRange(60000, 95000));
      expect(simulation.elapsedMs, simulation.lastLap!.lapMs);
      simulation.dispose();
    }
    await store.close();
  }

  test('sin conexión: 3 vueltas siguen ahí al reabrir la app', () async {
    await recordThreeLapsAndClose();

    final store = await openStore(path);
    final client = MockClient((_) => throw http.ClientException('modo avión'));
    final leaderboard = LeaderboardController(
      store,
      SyncService(store, RaceApi('http://servidor', client)),
    );
    await leaderboard.load();

    expect(leaderboard.rows, hasLength(3));
    expect(leaderboard.rows.every((row) => row.provisional), isTrue);
    expect(leaderboard.laps, hasLength(3));
    expect(leaderboard.pendingCount, 3);
    await store.close();
  });

  test(
    'extremo a extremo: las 3 vueltas llegan a la API real',
    skip: e2eUrl.isEmpty ? 'Requiere --dart-define=E2E_API_URL' : false,
    () async {
      await recordThreeLapsAndClose();

      final store = await openStore(path);
      final api = RaceApi(e2eUrl, http.Client());
      final leaderboard = LeaderboardController(store, SyncService(store, api));
      await leaderboard.load();
      await leaderboard.sync();

      expect(leaderboard.message, 'Vueltas sincronizadas: 3.');
      expect(leaderboard.pendingCount, 0);
      expect(leaderboard.rows.any((row) => row.provisional), isFalse);

      final remote = await api.fetchLeaderboard('trk-costa', null);
      for (final lap in leaderboard.laps) {
        final entry = remote.entries.firstWhere(
          (e) => e.driverId == lap.driverId,
        );
        expect(entry.bestLapMs, lessThanOrEqualTo(lap.lapMs));
      }

      await leaderboard.sync();
      expect(leaderboard.message, 'Todo está al día.');
      await store.close();
    },
  );
}
