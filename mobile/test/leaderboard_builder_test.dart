import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/domain/models.dart';
import 'package:formula_uno/logic/leaderboard_builder.dart';

import 'support.dart';

OfficialEntry official(int position, String driver, int ms) => OfficialEntry(
  position: position,
  driverId: driver,
  bestLapMs: ms,
  points: 0,
);

void main() {
  test('una vuelta local mejor adelanta y queda como provisional', () {
    final rows = buildLeaderboard(
      [official(1, 'drv-01', 70000), official(2, 'drv-02', 71000)],
      [newLap(driver: 'drv-02', ms: 69000)],
    );
    expect(rows.map((r) => r.driverId), ['drv-02', 'drv-01']);
    expect(rows.map((r) => r.provisional), [true, false]);
    expect(rows.map((r) => r.points), [25, 18]);
  });

  test('una vuelta local peor o rechazada no cambia nada', () {
    final rows = buildLeaderboard(
      [official(1, 'drv-01', 70000)],
      [newLap(ms: 75000), newLap(ms: 60000, status: SyncStatus.rejected)],
    );
    expect(rows.single.bestLapMs, 70000);
    expect(rows.single.provisional, isFalse);
  });

  test('en un empate va antes la fila oficial', () {
    final rows = buildLeaderboard(
      [official(1, 'drv-09', 70000)],
      [newLap(ms: 70000)],
    );
    expect(rows.map((r) => r.driverId), ['drv-09', 'drv-01']);
  });

  test('empates locales: primero la más antigua; el 11.º no puntúa', () {
    final rows = buildLeaderboard([], [
      for (var i = 12; i >= 1; i--)
        newLap(
          driver: 'drv-${'$i'.padLeft(2, '0')}',
          at: DateTime.utc(2026, 1, 1, 12, i),
        ),
    ]);
    expect(rows.first.driverId, 'drv-01');
    expect(rows.map((r) => r.points), [
      25,
      18,
      15,
      12,
      10,
      8,
      6,
      4,
      2,
      1,
      0,
      0,
    ]);
  });
}
