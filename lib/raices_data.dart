import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'routing_service.dart';

typedef Json = Map<String, dynamic>;

class Place {
  const Place(
    this.id,
    this.name,
    this.description,
    this.minutes, {
    this.imageUrl,
    this.points = 10,
    this.category = 'CULTURE',
    this.latitude,
    this.longitude,
    this.credit,
  });
  factory Place.fromJson(Json row) => Place(
    row['id'],
    row['name'],
    row['description'],
    row['visitDurationMinutes'],
    imageUrl: row['imageUrl'],
    points: row['visitPoints'],
    category: row['category'],
    latitude: (row['latitude'] as num?)?.toDouble(),
    longitude: (row['longitude'] as num?)?.toDouble(),
  );
  final int id, minutes, points;
  final String name, description, category;
  final String? imageUrl;
  final double? latitude, longitude;
  final String? credit;

  LatLng? get coordinates {
    if (latitude == null || longitude == null) return null;
    final point = LatLng(latitude!, longitude!);
    return point.isValid ? point : null;
  }
}

abstract interface class RaicesData {
  Future<void> initialize();
  Future<List<Json>> communities();
  Future<List<Place>> places(int communityId);
  Future<List<Json>> stories(int communityId);
  Future<List<Json>> routes();
  Future<Json> passport();
  Future<Json> createRoute(
    String name,
    List<int> ids, {
    TransportMode mode = TransportMode.walking,
  });
  Future<Json> startRoute(int id);
  Future<Json> completeRoute(int id);
  Future<Json> visit(int placeId);
  Future<List<Json>> quizzes(int placeId);
  Future<Json> answer(int quizId, int option);
  Future<List<Json>> rewards();
  Future<Json> redeem(int rewardId);
  String? redemptionCode(int rewardId);
  Future<Json> submitBusiness(Json form);
}

class ApiError implements Exception {
  const ApiError(this.message);
  final String message;
  @override
  String toString() => message;
}

class RaicesApi implements RaicesData {
  RaicesApi(
    this.preferences,
    this.client, {
    String baseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://localhost:8080/api/v1',
    ),
  }) : baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');
  final SharedPreferences preferences;
  final http.Client client;
  final String baseUrl;
  String? _token;
  int? _touristId;
  String get _sessionKey => 'api.$baseUrl.session';
  String _receiptKey(int rewardId) =>
      'api.$baseUrl.$_touristId.reward.$rewardId';

  @override
  Future<void> initialize() async {
    final stored = preferences.getString(_sessionKey);
    final session = stored == null
        ? await _post('tourists/session', personal: false)
        : jsonDecode(stored) as Json;
    if (stored == null &&
        !await preferences.setString(_sessionKey, jsonEncode(session))) {
      throw const ApiError('No se pudo guardar la sesión en este dispositivo.');
    }
    _token = session['sessionToken'] as String;
    _touristId = session['touristId'] as int;
  }

  Future<dynamic> _request(
    String path, {
    required bool personal,
    bool post = false,
    Json? body,
  }) async {
    final uri = Uri.parse('$baseUrl/$path');
    final headers = {
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (personal) 'Authorization': 'Bearer $_token',
    };
    late http.Response response;
    try {
      response =
          await (post
                  ? client.post(
                      uri,
                      headers: headers,
                      body: body == null ? null : jsonEncode(body),
                    )
                  : client.get(uri, headers: headers))
              .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const ApiError(
        'El servidor tardó demasiado en responder. Comprueba la conexión.',
      );
    } on http.ClientException {
      throw const ApiError(
        'No se pudo conectar con la API de Raíces. Comprueba que el backend esté en ejecución.',
      );
    }
    if (response.statusCode == 401 && personal) {
      throw const ApiError(
        'El servidor rechazó la sesión guardada. Comprueba que la API esté conectada a la base de datos correcta.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String? message;
      try {
        final error = jsonDecode(utf8.decode(response.bodyBytes));
        if (error is Map) message = error['message']?.toString();
      } on FormatException {
        /* Un proxy puede devolver una página de error. */
      }
      throw ApiError(
        message ?? 'La API devolvió el error HTTP ${response.statusCode}.',
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<List<Json>> _list(String path, {bool personal = true}) async =>
      (await _request(path, personal: personal) as List).cast<Json>();
  Future<Json> _post(String path, {Json? body, bool personal = true}) async =>
      await _request(path, personal: personal, post: true, body: body) as Json;

  @override
  Future<List<Json>> communities() => _list('communities', personal: false);
  @override
  Future<List<Place>> places(int communityId) async => (await _list(
    'communities/$communityId/places',
    personal: false,
  )).map(Place.fromJson).toList();
  @override
  Future<List<Json>> stories(int communityId) =>
      _list('communities/$communityId/stories', personal: false);
  @override
  Future<List<Json>> routes() => _list('routes');
  @override
  Future<Json> passport() async =>
      await _request('passport', personal: true) as Json;
  @override
  Future<Json> createRoute(
    String name,
    List<int> ids, {
    TransportMode mode = TransportMode.walking,
  }) => _post(
    'routes',
    body: {'name': name, 'placeIds': ids, 'transportMode': mode.apiValue},
  );
  @override
  Future<Json> startRoute(int id) => _post('routes/$id/start');
  @override
  Future<Json> completeRoute(int id) => _post('routes/$id/complete');
  @override
  Future<Json> visit(int placeId) =>
      _post('visits', body: {'placeId': placeId, 'verificationMethod': 'DEMO'});
  @override
  Future<List<Json>> quizzes(int placeId) => _list('places/$placeId/quizzes');
  @override
  Future<Json> answer(int quizId, int option) =>
      _post('quizzes/$quizId/answer', body: {'selectedOption': option});
  @override
  Future<List<Json>> rewards() => _list('rewards');
  @override
  Future<Json> redeem(int rewardId) async {
    final result = await _post('rewards/$rewardId/redeem');
    await preferences.setString(
      _receiptKey(rewardId),
      result['code'] as String,
    );
    return result;
  }

  @override
  String? redemptionCode(int rewardId) =>
      preferences.getString(_receiptKey(rewardId));
  @override
  Future<Json> submitBusiness(Json form) =>
      _post('business-requests', body: form);
}
