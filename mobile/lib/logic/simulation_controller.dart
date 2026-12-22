import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/race_store.dart';
import '../domain/models.dart';

/// Vuelta simulada: dura unos segundos, pero el cronómetro avanza acelerado
/// hasta el tiempo que se guarda.
class SimulationController extends ChangeNotifier {
  SimulationController(
    this._store, {
    required this.onLapSaved,
    this.duration = const Duration(seconds: 8),
    Random? random,
  }) : _random = random ?? Random();

  static const _minLapMs = 60000;
  static const _maxLapMs = 95000;

  final RaceStore _store;
  final Future<void> Function(Lap lap) onLapSaved;
  final Duration duration;
  final Random _random;

  List<Driver> drivers = const [];
  List<Track> tracks = const [];
  String? driverId;
  String? trackId;
  bool running = false;
  int elapsedMs = 0;
  Lap? lastLap;
  String? error;

  Timer? _timer;
  bool _disposed = false;

  Future<void> load() async {
    drivers = await _store.drivers();
    tracks = await _store.tracks();
    driverId = drivers.first.id;
    trackId = tracks.first.id;
    _notify();
  }

  void selectDriver(String id) {
    if (running) return;
    driverId = id;
    _notify();
  }

  void selectTrack(String id) {
    if (running) return;
    trackId = id;
    _notify();
  }

  void start() {
    final driver = driverId;
    final track = trackId;
    if (running || driver == null || track == null) return;

    final lapMs = _minLapMs + _random.nextInt(_maxLapMs - _minLapMs + 1);
    final watch = Stopwatch()..start();
    running = true;
    elapsedMs = 0;
    lastLap = null;
    error = null;
    _notify();

    _timer = Timer.periodic(const Duration(milliseconds: 33), (timer) {
      final progress =
          watch.elapsedMicroseconds / max(1, duration.inMicroseconds);
      if (progress < 1) {
        elapsedMs = (lapMs * progress).round();
        _notify();
        return;
      }
      timer.cancel();
      elapsedMs = lapMs;
      unawaited(_finish(driver, track, lapMs));
    });
  }

  Future<void> _finish(String driver, String track, int lapMs) async {
    final lap = Lap(
      id: const Uuid().v4(),
      driverId: driver,
      trackId: track,
      lapMs: lapMs,
      recordedAt: DateTime.now().toUtc(),
    );
    try {
      await _store.insertLap(lap);
      lastLap = lap;
      await onLapSaved(lap);
    } on Exception {
      error = 'No se pudo guardar la vuelta en el teléfono.';
    } finally {
      running = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
