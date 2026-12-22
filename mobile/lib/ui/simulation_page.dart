import 'package:material_ui/material_ui.dart';

import '../logic/simulation_controller.dart';
import 'format.dart';
import 'theme.dart';

class SimulationPage extends StatelessWidget {
  const SimulationPage({
    super.key,
    required this.controller,
    required this.viewer,
  });

  final SimulationController controller;
  final Widget viewer;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Fuera del ListenableBuilder: el cronómetro cambia 30 veces por segundo
        // y no debe reconstruir el visor 3D.
        AspectRatio(
          aspectRatio: 1.3,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, 0.35),
                radius: 0.9,
                colors: [Color(0xFF4A3E78), Palette.ink],
              ),
            ),
            child: viewer,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _Controls(controller),
          ),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls(this.controller);

  final SimulationController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c.drivers.isEmpty) return const SizedBox(height: 200);

    final status = switch (c) {
      SimulationController(:final error?) => error,
      SimulationController(running: true) => 'Vuelta en marcha',
      SimulationController(lastLap: _?) =>
        'Vuelta guardada en el teléfono, pendiente de sincronizar',
      _ => 'Listo para salir',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatLap(c.elapsedMs),
            key: const Key('timer'),
            style: TextStyle(
              fontSize: 68,
              height: 1.1,
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
              color: c.running ? Palette.lime : Palette.ivory,
            ),
          ),
        ),
        Text(
          status,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: c.error == null ? Palette.muted : Palette.danger,
          ),
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<String>(
          key: const Key('driver'),
          initialValue: c.driverId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Piloto'),
          items: [
            for (final d in c.drivers)
              DropdownMenuItem(
                value: d.id,
                child: Text(
                  '${d.name}, ${d.team}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: c.running ? null : (id) => c.selectDriver(id!),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const Key('track'),
          initialValue: c.trackId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Circuito'),
          items: [
            for (final t in c.tracks)
              DropdownMenuItem(
                value: t.id,
                child: Text(t.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: c.running ? null : (id) => c.selectTrack(id!),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: c.running ? null : c.start,
          child: const Text('Iniciar / Registrar vuelta'),
        ),
      ],
    );
  }
}
