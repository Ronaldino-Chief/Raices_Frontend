import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

enum TransportMode {
  walking('WALKING', 'A pie', 4.5),
  driving('DRIVING', 'En vehículo', 30);

  const TransportMode(this.apiValue, this.label, this.fallbackKmh);
  final String apiValue, label;
  final double fallbackKmh;

  static TransportMode fromApi(Object? value) =>
      value == driving.apiValue ? driving : walking;
}

class TouristPath {
  const TouristPath(
    this.points,
    this.kilometers,
    this.duration, {
    this.warning,
  });

  final List<LatLng> points;
  final double kilometers;
  final Duration duration;
  final String? warning;
}

class RoutingService {
  RoutingService({this.client, this.timeout = const Duration(seconds: 12)});

  final http.Client? client;
  final Duration timeout;
  List<LatLng>? _lastStops;
  TransportMode? _lastMode;
  TouristPath? _lastPath;

  Future<TouristPath> calculate(List<LatLng> stops, TransportMode mode) async {
    if (stops.length < 2 || stops.any((point) => !point.isValid)) {
      throw ArgumentError(
        'Se requieren al menos dos paradas con coordenadas válidas.',
      );
    }
    final points = List<LatLng>.unmodifiable(stops);
    if (_lastMode == mode && listEquals(_lastStops, points)) return _lastPath!;
    try {
      final get = client?.get ?? http.get;
      final coordinates = points
          .map((p) => '${p.longitude},${p.latitude}')
          .join(';');
      final response = await get(
        Uri.https('router.project-osrm.org', '/route/v1/driving/$coordinates', {
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'false',
        }),
      ).timeout(timeout);
      if (response.statusCode != 200) {
        return _approximate(
          points,
          mode,
          'OSRM no pudo calcular el recorrido.',
        );
      }
      final route = _parse(jsonDecode(utf8.decode(response.bodyBytes)), mode);
      _lastStops = points;
      _lastMode = mode;
      _lastPath = route;
      return route;
    } on TimeoutException {
      return _approximate(points, mode, 'OSRM tardó demasiado en responder.');
    } on http.ClientException {
      return _approximate(points, mode, 'No se pudo conectar con OSRM.');
    } on FormatException {
      return _approximate(points, mode, 'OSRM devolvió un trazado incompleto.');
    }
  }

  TouristPath _parse(Object? data, TransportMode mode) {
    if (data
        case {
          'code': 'Ok',
          'routes': [
            {
              'geometry': {
                'type': 'LineString',
                'coordinates': List coordinates,
              },
              'distance': num meters,
              'duration': num seconds,
            },
            ...,
          ],
        }
        when coordinates.length >= 2 &&
            meters.isFinite &&
            meters >= 0 &&
            seconds.isFinite &&
            seconds >= 0) {
      final points = <LatLng>[];
      for (final coordinate in coordinates) {
        if (coordinate case [num lon, num lat, ...]) {
          final point = LatLng(lat.toDouble(), lon.toDouble());
          if (point.isValid) {
            points.add(point);
            continue;
          }
        }
        throw const FormatException('Coordenada inválida');
      }
      return TouristPath(
        List.unmodifiable(points),
        meters / 1000,
        Duration(
          seconds: mode == TransportMode.walking
              ? (meters / 1000 / mode.fallbackKmh * 3600).ceil()
              : seconds.ceil(),
        ),
      );
    }
    throw const FormatException('Ruta GeoJSON inválida');
  }

  TouristPath _approximate(
    List<LatLng> stops,
    TransportMode mode,
    String reason,
  ) {
    const distance = Distance(calculator: Haversine(), roundResult: false);
    var meters = 0.0;
    for (var i = 1; i < stops.length; i++) {
      meters += distance(stops[i - 1], stops[i]);
    }
    final km = meters / 1000;
    return TouristPath(
      stops,
      km,
      Duration(seconds: (km / mode.fallbackKmh * 3600).ceil()),
      warning: reason,
    );
  }
}
