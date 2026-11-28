import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:raices_frontend/main.dart';
import 'package:raices_frontend/raices_data.dart';

http.Response reply(Object value, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(value)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets(
    'una visita confirmada aparece en el pasaporte tras recargar con la misma sesión',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'mock.visited': <String>['1'],
      });
      final prefs = await SharedPreferences.getInstance();
      var sessions = 0;
      var visitAttempts = 0;
      var visited = false;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/tourists/session') {
          expect(request.method, 'POST');
          sessions++;
          return reply({'touristId': 23, 'sessionToken': 'prueba'}, 201);
        }
        if (path.startsWith('/api/v1/communities')) {
          expect(request.headers.containsKey('Authorization'), isFalse);
        } else {
          expect(request.headers['Authorization'], 'Bearer prueba');
        }
        return switch (path) {
          '/api/v1/communities' => reply([
            {'id': 7, 'name': 'Valle'},
          ]),
          '/api/v1/communities/7/places' => reply([
            {
              'id': 42,
              'name': 'Museo del Valle',
              'description': 'Museo',
              'category': 'CULTURE',
              'visitDurationMinutes': 25,
              'visitPoints': 15,
            },
          ]),
          '/api/v1/communities/7/stories' || '/api/v1/routes' => reply([]),
          '/api/v1/passport' => reply({
            'visitedPlaceIds': visited ? [42] : [],
            'availablePoints': visited ? 15 : 0,
            'totalEarnedPoints': visited ? 15 : 0,
            'level': 'VISITOR',
          }),
          '/api/v1/visits' => (() {
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'placeId': 42,
              'verificationMethod': 'DEMO',
            });
            visitAttempts++;
            if (visitAttempts == 1) {
              return reply({
                'message': 'Visita temporalmente indisponible',
              }, 409);
            }
            visited = true;
            return reply({'placeId': 42, 'earnedPoints': 15}, 201);
          })(),
          _ => throw StateError(path),
        };
      });
      Future<void> launch() async {
        await tester.pumpWidget(
          RaicesApp(preferences: prefs, data: RaicesApi(prefs, client)),
        );
        await tester.pumpAndSettle();
      }

      await launch();
      await tester.ensureVisible(find.text('Museo del Valle'));
      await tester.tap(find.text('Museo del Valle'));
      await tester.pumpAndSettle();
      final visit = find.text('Registrar visita · demo');
      await tester.ensureVisible(visit);
      await tester.tap(visit);
      await tester.pumpAndSettle();
      expect(find.text('Visita temporalmente indisponible'), findsOneWidget);
      expect(visited, isFalse);
      await tester.tap(visit);
      await tester.pumpAndSettle();
      expect(find.text('Visitado'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await launch();
      await tester.tap(find.text('Pasaporte'));
      await tester.pumpAndSettle();
      expect(find.text('15 puntos históricos'), findsOneWidget);
      expect(find.text('Visitado'), findsOneWidget);
      expect(sessions, 1);
      expect(visitAttempts, 2);
      expect(prefs.getStringList('mock.visited'), ['1']);
    },
  );

  test(
    'rutas, retos, canjes y solicitudes respetan el contrato de la API',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final calls = <(String, String, dynamic)>[];
      final api = RaicesApi(
        prefs,
        MockClient((r) async {
          calls.add((
            r.method,
            r.url.path,
            r.body.isEmpty ? null : jsonDecode(r.body),
          ));
          if (r.url.path.endsWith('/session')) {
            return reply({'touristId': 14, 'sessionToken': 'prueba'}, 201);
          }
          expect(r.headers['Authorization'], 'Bearer prueba');
          if (r.method == 'GET') return reply([]);
          if (r.url.path.endsWith('/redeem')) {
            return reply({'code': 'RAI-ABCD', 'availablePoints': 8}, 201);
          }
          if (r.url.path.endsWith('/answer')) {
            return reply({'correct': true, 'earnedPoints': 5});
          }
          return reply({'id': 88, 'status': 'PENDING'}, 201);
        }),
      );
      await api.initialize();
      final route = await api.createRoute('Mi paseo', [42, 67]);
      await api.startRoute(route['id']);
      await api.completeRoute(route['id']);
      expect(await api.quizzes(42), isEmpty);
      expect((await api.answer(19, 1))['earnedPoints'], 5);
      expect(await api.rewards(), isEmpty);
      await api.redeem(63);
      expect(api.redemptionCode(63), 'RAI-ABCD');
      final form = {
        'communityId': 7,
        'name': 'Taller',
        'category': 'CRAFTS',
        'description': 'Tejidos',
        'contact': 'Contacto',
      };
      await api.submitBusiness(form);
      expect(calls.map((c) => '${c.$1} ${c.$2}'), [
        'POST /api/v1/tourists/session',
        'POST /api/v1/routes',
        'POST /api/v1/routes/88/start',
        'POST /api/v1/routes/88/complete',
        'GET /api/v1/places/42/quizzes',
        'POST /api/v1/quizzes/19/answer',
        'GET /api/v1/rewards',
        'POST /api/v1/rewards/63/redeem',
        'POST /api/v1/business-requests',
      ]);
      expect(calls[1].$3, {
        'name': 'Mi paseo',
        'placeIds': [42, 67],
        'transportMode': 'WALKING',
      });
      expect(calls[5].$3, {'selectedOption': 1});
      expect(calls.last.$3, form);
    },
  );
}
