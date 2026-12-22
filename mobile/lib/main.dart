import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'data/race_api.dart';
import 'data/race_store.dart';
import 'logic/leaderboard_controller.dart';
import 'logic/simulation_controller.dart';
import 'logic/sync_service.dart';
import 'ui/app.dart';
import 'ui/car_viewer.dart';

/// 10.0.2.2 es el ordenador visto desde el emulador de Android. Para un teléfono
/// físico se cambia con --dart-define=API_URL=...
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://10.0.2.2:8080',
);

/// Solo conecta las capas y carga los datos locales; nunca espera a la red.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final path = p.join(await getDatabasesPath(), 'formula_uno.db');
  final store = await RaceStore.open(databaseFactory, path);
  final api = RaceApi(apiUrl, http.Client());

  final leaderboard = LeaderboardController(store, SyncService(store, api));
  final simulation = SimulationController(
    store,
    onLapSaved: (lap) => leaderboard.showTrack(lap.trackId),
  );
  await leaderboard.load();
  await simulation.load();

  runApp(
    RaceApp(
      simulation: simulation,
      leaderboard: leaderboard,
      viewer: const CarViewer(),
    ),
  );
}
