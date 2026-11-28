import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'raices_data.dart';
import 'routing_service.dart';

class MockData implements RaicesData {
  MockData(this.preferences);
  final SharedPreferences preferences;
  static const catalog = [
    Place(
      1,
      'Casa Museo Moto Méndez',
      'Espacio dedicado al legado de Eustaquio Méndez.',
      30,
      latitude: -21.41738,
      longitude: -64.74970,
    ),
    Place(
      2,
      'Plaza principal de San Lorenzo',
      'Espacio público del centro de San Lorenzo.',
      15,
      latitude: -21.41792,
      longitude: -64.74936,
    ),
    Place(
      3,
      'Iglesia de San Lorenzo',
      'Patrimonio religioso de la localidad.',
      20,
      latitude: -21.41869,
      longitude: -64.74959,
    ),
  ];

  @override
  Future<void> initialize() async {}
  @override
  Future<List<Json>> communities() async => [
    {'id': 1, 'name': 'San Lorenzo'},
  ];
  @override
  Future<List<Place>> places(int communityId) async => catalog;
  @override
  Future<List<Json>> stories(int communityId) async => [
    {
      'id': 1,
      'placeId': 1,
      'title': 'El legado del Moto Méndez',
      'content': 'La Casa Museo Moto Méndez es un espacio dedicado a la memoria de Eustaquio Méndez y al patrimonio de San Lorenzo.',
      'source': 'Fuente histórica pendiente de validación.',
    },
  ];

  List<String> get _visited => preferences.getStringList('mock.visited') ?? [];
  bool _flag(String name) => preferences.getBool('mock.$name') ?? false;
  @override
  Future<Json> passport() async {
    final total =
        _visited.length * 10 +
        (_flag('quiz') ? 5 : 0) +
        (_flag('bonus') ? 20 : 0);
    return {
      'totalEarnedPoints': total,
      'availablePoints': total - (_flag('redeemed') ? 20 : 0),
      'visitedPlaceIds': _visited.map(int.parse).toList(),
      'level': total >= 100
          ? 'CULTURAL_AMBASSADOR'
          : total >= 60
          ? 'CONNOISSEUR'
          : total >= 30
          ? 'EXPLORER'
          : 'VISITOR',
    };
  }

  @override
  Future<List<Json>> routes() async {
    final list = (jsonDecode(
      preferences.getString('mock.routes') ?? '[]',
    ) as List).cast<Json>();
    for (final entry in list.indexed) {
      entry.$2['id'] ??= entry.$1 + 1;
    }
    return list;
  }

  @override
  Future<Json> createRoute(
    String name,
    List<int> ids, {
    TransportMode mode = TransportMode.walking,
  }) async {
    final list = await routes();
    final route = {
      'id': list.length + 1,
      'name': name,
      'placeIds': ids,
      'communityId': 1,
      'status': 'PENDING',
      'transportMode': mode.apiValue,
    };
    await preferences.setString('mock.routes', jsonEncode([...list, route]));
    return route;
  }

  Future<Json> _status(int id, String status) async {
    final list = await routes();
    final route = list.firstWhere((r) => r['id'] == id);
    route['status'] = status;
    await preferences.setString('mock.routes', jsonEncode(list));
    return route;
  }

  @override
  Future<Json> startRoute(int id) => _status(id, 'IN_PROGRESS');
  @override
  Future<Json> completeRoute(int id) async {
    final route = await _status(id, 'COMPLETED');
    if ((route['placeIds'] as List).length >= 2) {
      await preferences.setBool('mock.bonus', true);
    }
    return {'route': route};
  }

  @override
  Future<Json> visit(int placeId) async {
    final visited = _visited;
    if (!visited.contains('$placeId')) {
      await preferences.setStringList('mock.visited', [...visited, '$placeId']);
    }
    return {
      'placeId': placeId,
      'earnedPoints': visited.contains('$placeId') ? 0 : 10,
    };
  }

  @override
  Future<List<Json>> quizzes(int placeId) async => placeId == 1
      ? [
          {
            'id': 1,
            'placeId': 1,
            'question': '¿A quién está dedicada la Casa Museo Moto Méndez?',
            'options': [
              'Eustaquio Méndez',
              'Simón Bolívar',
              'Antonio José de Sucre',
            ],
          },
        ]
      : [];
  @override
  Future<Json> answer(int quizId, int option) async {
    final earned = option == 0 && !_flag('quiz') ? 5 : 0;
    if (option == 0) await preferences.setBool('mock.quiz', true);
    return {
      'correct': option == 0,
      'earnedPoints': earned,
      'explanation': 'La Casa Museo está dedicada a Eustaquio Méndez.',
    };
  }

  @override
  Future<List<Json>> rewards() async => [
    {
      'id': 1,
      'title': 'Postal digital',
      'description': 'Recompensa de demostración',
      'requiredPoints': 20,
      'stock': 1,
      'isDemo': true,
    },
  ];
  @override
  String? redemptionCode(int rewardId) =>
      _flag('redeemed') ? 'RAICES-POSTAL' : null;
  @override
  Future<Json> redeem(int rewardId) async {
    if (!_flag('redeemed') && (await passport())['availablePoints'] < 20) {
      throw const ApiError('Puntos insuficientes');
    }
    await preferences.setBool('mock.redeemed', true);
    return {'code': redemptionCode(rewardId)};
  }

  @override
  Future<Json> submitBusiness(Json form) async {
    final pending = preferences.getStringList('mock.businessRequests') ?? [];
    final result = {'id': pending.length + 1, 'status': 'PENDING'};
    await preferences.setStringList('mock.businessRequests', [
      ...pending,
      jsonEncode({...form, ...result}),
    ]);
    return result;
  }
}
