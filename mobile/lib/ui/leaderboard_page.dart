import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../logic/leaderboard_controller.dart';
import 'format.dart';
import 'theme.dart';

class LeaderboardPage extends StatelessWidget {
  const LeaderboardPage({super.key, required this.controller});

  final LeaderboardController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(
            'Clasificación',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final t in c.tracks)
                ChoiceChip(
                  label: Text(t.name),
                  selected: t.id == c.trackId,
                  selectedColor: Palette.violet,
                  onSelected: (_) => c.showTrack(t.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _SyncPanel(c),
          const SizedBox(height: 20),
          if (c.rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Todavía no hay tiempos en este circuito. Registra una vuelta '
                'en la pestaña Pista.',
              ),
            ),
          for (final row in c.rows) _Row(row, c.drivers[row.driverId]),
          if (c.laps.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text(
              'Vueltas de este teléfono',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            for (final lap in c.laps) _LapTile(lap, c.drivers[lap.driverId]),
          ],
        ],
      );
    },
  );
}

class _SyncPanel extends StatelessWidget {
  const _SyncPanel(this.controller);

  final LeaderboardController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final lastSync = c.lastSync;
    final message = c.message;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Palette.panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            lastSync == null
                ? 'Sin sincronizar todavía'
                : 'Última sincronización: ${formatDate(lastSync)}',
          ),
          const SizedBox(height: 2),
          Text(
            'Vueltas pendientes: ${c.pendingCount}',
            style: TextStyle(
              color: c.pendingCount > 0 ? Palette.lime : Palette.muted,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                color: c.messageIsError ? Palette.danger : Palette.ivory,
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: c.syncing ? null : c.sync,
            child: Text(c.syncing ? 'Sincronizando…' : 'Sincronizar'),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.row, this.driver);

  final LeaderboardRow row;
  final Driver? driver;

  @override
  Widget build(BuildContext context) {
    const numbers = TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w700,
      fontFeatures: tabular,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Palette.line)),
      ),
      child: Row(
        children: [
          SizedBox(width: 32, child: Text('${row.position}', style: numbers)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driver?.name ?? row.driverId,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  row.provisional ? 'Provisional' : driver?.team ?? '',
                  style: TextStyle(
                    fontSize: 13,
                    color: row.provisional ? Palette.lime : Palette.muted,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatLap(row.bestLapMs), style: numbers),
              Text(
                row.points == 1 ? '1 punto' : '${row.points} puntos',
                style: const TextStyle(fontSize: 13, color: Palette.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LapTile extends StatelessWidget {
  const _LapTile(this.lap, this.driver);

  final Lap lap;
  final Driver? driver;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (lap.status) {
      SyncStatus.pending => ('Pendiente', Palette.lime),
      SyncStatus.synced => ('Sincronizada', Palette.muted),
      SyncStatus.rejected => (
        'Rechazada: ${describeReason(lap.rejectReason)}',
        Palette.danger,
      ),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(driver?.name ?? lap.driverId),
      subtitle: Text(label, style: TextStyle(color: color)),
      trailing: Text(
        formatLap(lap.lapMs),
        style: const TextStyle(fontSize: 15, fontFeatures: tabular),
      ),
    );
  }
}
