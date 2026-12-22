import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/data/race_api.dart';
import 'package:formula_uno/data/race_store.dart';
import 'package:formula_uno/logic/leaderboard_controller.dart';
import 'package:formula_uno/logic/simulation_controller.dart';
import 'package:formula_uno/logic/sync_service.dart';
import 'package:formula_uno/ui/app.dart';
import 'package:formula_uno/ui/car_viewer.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('sin modelo 3D ni red se registra una vuelta y se ve', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late RaceStore store;
    late LeaderboardController leaderboard;
    late SimulationController simulation;
    await tester.runAsync(() async {
      store = await openStore();
      final client = MockClient((_) => throw http.ClientException('sin red'));
      leaderboard = LeaderboardController(
        store,
        SyncService(store, RaceApi('http://servidor', client)),
      );
      simulation = SimulationController(
        store,
        duration: const Duration(milliseconds: 100),
        onLapSaved: (lap) => leaderboard.showTrack(lap.trackId),
      );
      await leaderboard.load();
      await simulation.load();
    });

    await tester.pumpWidget(
      RaceApp(
        simulation: simulation,
        leaderboard: leaderboard,
        viewer: const CarViewer(modelAsset: 'assets/models/no_existe.glb'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Monoplaza'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Iniciar / Registrar vuelta'));
      expect(simulation.running, isTrue);
      while (simulation.running) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Vuelta guardada'), findsOneWidget);

    await tester.tap(find.text('Clasificación').last);
    await tester.pumpAndSettle();
    expect(find.text('Provisional'), findsOneWidget);
    expect(find.text('Vueltas pendientes: 1'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);

    await tester.runAsync(leaderboard.sync);
    await tester.pumpAndSettle();
    expect(find.textContaining('No hay conexión'), findsOneWidget);
    expect(find.text('Vueltas pendientes: 1'), findsOneWidget);

    await tester.runAsync(store.close);
  });
}
