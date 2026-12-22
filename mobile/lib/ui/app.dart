import 'package:material_ui/material_ui.dart';

import '../logic/leaderboard_controller.dart';
import '../logic/simulation_controller.dart';
import 'leaderboard_page.dart';
import 'simulation_page.dart';
import 'theme.dart';

class RaceApp extends StatefulWidget {
  const RaceApp({
    super.key,
    required this.simulation,
    required this.leaderboard,
    required this.viewer,
  });

  final SimulationController simulation;
  final LeaderboardController leaderboard;
  final Widget viewer;

  @override
  State<RaceApp> createState() => _RaceAppState();
}

class _RaceAppState extends State<RaceApp> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Fórmula Uno',
    theme: buildTheme(),
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: SafeArea(
        // Conserva las dos pestañas para no recargar el modelo 3D al volver.
        child: IndexedStack(
          index: _tab,
          children: [
            SimulationPage(
              controller: widget.simulation,
              viewer: widget.viewer,
            ),
            LeaderboardPage(controller: widget.leaderboard),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.sports_motorsports),
            label: 'Pista',
          ),
          NavigationDestination(
            icon: Icon(Icons.leaderboard),
            label: 'Clasificación',
          ),
        ],
      ),
    ),
  );
}
