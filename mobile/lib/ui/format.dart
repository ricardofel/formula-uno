/// 71234 → `1:11.234`
String formatLap(int ms) {
  final minutes = ms ~/ 60000;
  final seconds = (ms % 60000) ~/ 1000;
  return '$minutes:${_pad(seconds)}.${_pad(ms % 1000, 3)}';
}

String formatDate(DateTime date) {
  final d = date.toLocal();
  return '${_pad(d.day)}/${_pad(d.month)}/${d.year} ${_pad(d.hour)}:${_pad(d.minute)}';
}

String describeReason(String? reason) => switch (reason) {
  'lap_too_fast' => 'tiempo demasiado bajo',
  'unknown_driver' => 'piloto desconocido',
  'unknown_track' => 'circuito desconocido',
  'id_conflict' => 'ya existe con otros datos',
  'malformed_lap' => 'datos incompletos',
  _ => reason ?? 'sin motivo',
};

String _pad(int value, [int width = 2]) => '$value'.padLeft(width, '0');
