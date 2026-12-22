import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/models.dart';

/// Fallo al hablar con el servidor, con un mensaje que se puede mostrar.
class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Único punto con HTTP. Convierte cualquier fallo de red o de formato en
/// [ApiException], para que la lógica no dependa del cliente que se use.
class RaceApi {
  RaceApi(this._baseUrl, this._client);

  static const _timeout = Duration(seconds: 15);

  final String _baseUrl;
  final http.Client _client;

  Future<List<LapResult>> sendBatch(List<Lap> laps) async {
    final body = await _request(
      () => _client.post(
        Uri.parse('$_baseUrl/sync/batch'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'laps': [
            for (final lap in laps)
              {
                'id': lap.id,
                'driver_id': lap.driverId,
                'track_id': lap.trackId,
                'lap_ms': lap.lapMs,
                'recorded_at': lap.recordedAt.toUtc().toIso8601String(),
              },
          ],
        }),
      ),
    );
    return _parse(
      () => [
        for (final result in body['results'] as List)
          LapResult(result['id'] as String, switch (result['status']) {
            'accepted' || 'duplicate' => SyncStatus.synced,
            'rejected' => SyncStatus.rejected,
            final other => throw FormatException('Estado desconocido: $other'),
          }, result['reason'] as String?),
      ],
    );
  }

  Future<LeaderboardDownload> fetchLeaderboard(
    String trackId,
    String? updatedAfter,
  ) async {
    final uri = Uri.parse('$_baseUrl/leaderboard').replace(
      queryParameters: {'track_id': trackId, 'updated_after': ?updatedAfter},
    );
    final body = await _request(() => _client.get(uri));
    return _parse(
      () => LeaderboardDownload(
        changed: body['changed'] as bool,
        serverTime: body['server_time'] as String,
        entries: [
          for (final entry in body['entries'] as List)
            OfficialEntry(
              position: entry['position'] as int,
              driverId: entry['driver_id'] as String,
              bestLapMs: entry['best_lap_ms'] as int,
              points: entry['points'] as int,
            ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>> _request(
    Future<http.Response> Function() send,
  ) async {
    final http.Response response;
    try {
      response = await send().timeout(_timeout);
    } on TimeoutException {
      throw const ApiException('El servidor tardó demasiado en responder.');
    } on Exception {
      // `http` lanza tipos distintos según la plataforma cuando no hay red.
      throw const ApiException('No hay conexión con el servidor.');
    }
    if (response.statusCode != 200) {
      throw ApiException(
        'El servidor respondió con un error (${response.statusCode}).',
      );
    }
    return _parse(
      () => jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  static T _parse<T>(T Function() read) {
    try {
      return read();
    } on Object {
      throw const ApiException('El servidor envió una respuesta inesperada.');
    }
  }
}
