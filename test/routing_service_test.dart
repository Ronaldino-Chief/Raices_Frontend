import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:raices_frontend/routing_service.dart';

void main() {
  const stops = [LatLng(-21.42, -64.75), LatLng(-21.43, -64.76)];

  for (final mode in TransportMode.values) {
    test(
      'OSRM conserva las paradas y calcula el tiempo ${mode.label}',
      () async {
        final service = RoutingService(
          client: MockClient((request) async {
            expect(request.method, 'GET');
            expect(request.url.host, 'router.project-osrm.org');
            expect(
              request.url.path,
              '/route/v1/driving/-64.75,-21.42;-64.76,-21.43',
            );
            expect(request.url.queryParameters['geometries'], 'geojson');
            return http.Response(
              jsonEncode({
                'code': 'Ok',
                'routes': [
                  {
                    'geometry': {
                      'type': 'LineString',
                      'coordinates': [
                        [-64.75, -21.42],
                        [-64.76, -21.43],
                      ],
                    },
                    'distance': 3200,
                    'duration': 415,
                  },
                ],
              }),
              200,
            );
          }),
        );
        final path = await service.calculate(stops, mode);
        expect(path.warning, isNull);
        expect(path.points, stops);
        expect(path.kilometers, 3.2);
        expect(
          path.duration.inSeconds,
          mode == TransportMode.driving ? 415 : 2560,
        );
      },
    );
  }

  test(
    'errores de OSRM conservan una ruta aproximada y permiten reintentar',
    () async {
      for (final handler in <Future<http.Response> Function(http.Request)>[
        (_) => Completer<http.Response>().future,
        (_) async => throw http.ClientException('offline'),
        (_) async => http.Response('', 503),
        (_) async => http.Response('{"code":"NoRoute","routes":[]}', 200),
        (_) async => http.Response('<html>', 200),
      ]) {
        final service = RoutingService(
          client: MockClient(handler),
          timeout: const Duration(milliseconds: 20),
        );
        final path = await service.calculate(stops, TransportMode.walking);
        expect(path.warning, isNotNull);
        expect(path.points, stops);
      }
    },
  );
}
