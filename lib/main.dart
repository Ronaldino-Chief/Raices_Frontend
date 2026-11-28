import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mock_data.dart';
import 'location_map.dart';
import 'raices_data.dart';
import 'routing_service.dart';
import 'san_lorenzo_content.dart';
import 'tourist_route_map.dart';

const forest = Color(0xff204b3b);
const cream = Color(0xfff6f1e6);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const useMockData = bool.fromEnvironment('USE_MOCK_DATA');
  final preferences = await SharedPreferences.getInstance();
  final data = useMockData
      ? MockData(preferences)
      : RaicesApi(preferences, http.Client());
  runApp(RaicesApp(preferences: preferences, data: data));
}

class RaicesApp extends StatefulWidget {
  const RaicesApp({
    super.key,
    required this.preferences,
    required this.data,
    this.routingService,
  });
  final SharedPreferences preferences;
  final RaicesData data;
  final RoutingService? routingService;

  @override
  State<RaicesApp> createState() => _RaicesAppState();
}

class _RaicesAppState extends State<RaicesApp> {
  final navigatorKey = GlobalKey<NavigatorState>();
  late final routing = widget.routingService ?? RoutingService();
  int tab = 0;
  String search = '';
  RaicesData get data => widget.data;
  List<Json> communities = [], routes = [];
  final placesByCommunity = <int, List<Place>>{};
  final storiesByCommunity = <int, List<Json>>{};
  int? communityId;
  List<Place> get places => placesByCommunity[communityId] ?? [];
  List<Json> get stories => storiesByCommunity[communityId] ?? [];
  Place? findPlace(int id) => placesByCommunity.values
      .expand((list) => list)
      .where((p) => p.id == id)
      .firstOrNull;
  String get communityName =>
      communities.where((c) => c['id'] == communityId).firstOrNull?['name'] ??
      '';
  List<int> selected = [];
  Set<int> visited = {};
  int totalPoints = 0, availablePoints = 0;
  String level = '';
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    load();
  }

  void applyPassport(Json passport) {
    visited = (passport['visitedPlaceIds'] as List).cast<int>().toSet();
    totalPoints = passport['totalEarnedPoints'];
    availablePoints = passport['availablePoints'];
    level =
        const {
          'VISITOR': 'Visitante',
          'EXPLORER': 'Explorador',
          'CONNOISSEUR': 'Conocedor',
          'CULTURAL_AMBASSADOR': 'Embajador cultural',
        }[passport['level']] ??
        passport['level'];
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      await data.initialize();
      final catalog = await data.communities();
      final personalRoutes = await data.routes();
      final passport = await data.passport();
      final catalogs = await Future.wait(
        catalog.map((c) async {
          final id = c['id'] as int;
          final locations = await data.places(id);
          return (
            id,
            c['name'] == 'San Lorenzo'
                ? locations.map(enrichSanLorenzoPlace).toList()
                : locations,
            await data.stories(id),
          );
        }),
      );
      if (!mounted) return;
      setState(() {
        communities = catalog;
        for (final (id, locations, articles) in catalogs) {
          placesByCommunity[id] = locations;
          storiesByCommunity[id] = articles;
        }
        communityId = catalog.firstOrNull?['id'];
        if (data is MockData) {
          selected = (widget.preferences.getStringList('mock.selected') ?? [])
              .map(int.parse)
              .where((id) => findPlace(id) != null)
              .toList();
        }
        routes = personalRoutes;
        applyPassport(passport);
        loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          loading = false;
          loadError = error.toString();
        });
      }
    }
  }

  void notify(String message) {
    final context = navigatorKey.currentContext;
    if (context != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> refreshPassport() async {
    try {
      final passport = await data.passport();
      if (mounted) setState(() => applyPassport(passport));
    } catch (error) {
      notify(
        'Operación confirmada. No se pudo actualizar el pasaporte: $error',
      );
    }
  }

  void updateSelection(VoidCallback change) {
    setState(change);
    if (data is MockData) {
      widget.preferences.setStringList(
        'mock.selected',
        selected.map((id) => '$id').toList(),
      );
    }
  }

  Future<void> open(Widget page) => navigatorKey.currentState!.push(
    MaterialPageRoute<void>(builder: (_) => page),
  );

  Future<void> detail(Place place) {
    return open(
      StatefulBuilder(
        builder: (context, refresh) => Scaffold(
          appBar: AppBar(),
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PlaceImage(imageUrl: place.imageUrl, height: 220),
                  if (place.credit != null)
                    SelectableText(
                      place.credit!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 24),
                  const Text('LUGAR DE INTERÉS'),
                  Text(
                    place.name,
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  Text(
                    communities
                            .where(
                              (c) => (placesByCommunity[c['id']] ?? []).any(
                                (p) => p.id == place.id,
                              ),
                            )
                            .firstOrNull?['name'] ??
                        '',
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '${place.minutes} min de visita estimada · +${place.points} puntos',
                  ),
                  const SizedBox(height: 24),
                  Text(place.description),
                  const SizedBox(height: 32),
                  FilledButton(
                    onPressed:
                        !places.contains(place) ||
                            selected.contains(place.id) ||
                            selected.length >= 20
                        ? null
                        : () {
                            updateSelection(() => selected.add(place.id));
                            refresh(() {});
                          },
                    child: Text(
                      selected.contains(place.id)
                          ? 'Añadido a mi ruta'
                          : 'Añadir a mi ruta',
                    ),
                  ),
                  _ActionButton(
                    label: visited.contains(place.id)
                        ? 'Visitado'
                        : 'Registrar visita · demo',
                    action: visited.contains(place.id)
                        ? null
                        : () async {
                            final result = await data.visit(place.id);
                            if (mounted) {
                              setState(() {
                                visited.add(result['placeId']);
                                totalPoints =
                                    result['totalPoints'] ?? totalPoints;
                                availablePoints =
                                    result['availablePoints'] ??
                                    availablePoints;
                              });
                            }
                            await refreshPassport();
                            if (context.mounted) refresh(() {});
                            notify(
                              'Visita registrada · +${result['earnedPoints']} puntos',
                            );
                          },
                  ),
                  TextButton(
                    onPressed: () => quizScreen([place]),
                    child: const Text('Retos del lugar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void builder() {
    String name = 'Mi aventura';
    var mode = TransportMode.walking;
    open(
      StatefulBuilder(
        builder: (context, refresh) => Scaffold(
          appBar: AppBar(title: const Text('Crear ruta')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TextFormField(
                initialValue: name,
                maxLength: 150,
                onChanged: (value) => name = value,
                decoration: const InputDecoration(
                  labelText: 'Nombre de la ruta',
                ),
              ),
              const SizedBox(height: 16),
              _ModeSelector(
                mode: mode,
                onChanged: (value) => refresh(() => mode = value),
              ),
              routeMap(selected, mode),
              const SizedBox(height: 16),
              const Text('Selecciona tus paradas'),
              for (final (index, id) in selected.indexed)
                ListTile(
                  leading: CircleAvatar(child: Text('${index + 1}')),
                  title: Text(findPlace(id)?.name ?? 'Lugar $id'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Subir parada',
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: index == 0
                            ? null
                            : () {
                                updateSelection(
                                  () => selected.insert(
                                    index - 1,
                                    selected.removeAt(index),
                                  ),
                                );
                                refresh(() {});
                              },
                      ),
                      IconButton(
                        tooltip: 'Bajar parada',
                        icon: const Icon(Icons.arrow_downward),
                        onPressed: index == selected.length - 1
                            ? null
                            : () {
                                updateSelection(
                                  () => selected.insert(
                                    index + 1,
                                    selected.removeAt(index),
                                  ),
                                );
                                refresh(() {});
                              },
                      ),
                      IconButton(
                        tooltip: 'Quitar parada',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          updateSelection(() => selected.remove(id));
                          refresh(() {});
                        },
                      ),
                    ],
                  ),
                ),
              for (final place in places.where((p) => !selected.contains(p.id)))
                CheckboxListTile(
                  title: Text(place.name),
                  value: false,
                  onChanged: selected.length >= 20
                      ? null
                      : (_) {
                          updateSelection(() => selected.add(place.id));
                          refresh(() {});
                        },
                ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () {
                        if (name.trim().isEmpty) return;
                        preview(
                          name.trim(),
                          List<int>.from(selected),
                          mode,
                          clearSelection: true,
                        );
                      },
                child: const Text('Ver vista previa'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TouristRouteMap routeMap(List<int> ids, TransportMode mode) =>
      TouristRouteMap(
        stops: ids.map(findPlace).toList(),
        mode: mode,
        service: routing,
      );

  void preview(
    String name,
    List<int> ids,
    TransportMode mode, {
    bool clearSelection = false,
  }) {
    open(
      Scaffold(
        appBar: AppBar(title: const Text('Vista previa')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(name, style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 16),
            Text('${ids.length} paradas'),
            routeMap(ids, mode),
            for (final entry in ids.indexed)
              ListTile(
                leading: CircleAvatar(child: Text('${entry.$1 + 1}')),
                title: Text(
                  places.firstWhere((place) => place.id == entry.$2).name,
                ),
              ),
            Builder(
              builder: (context) => _ActionButton(
                label: 'Guardar ruta',
                action: () async {
                  final saved = await data.createRoute(name, ids, mode: mode);
                  if (!mounted) return;
                  setState(() => routes = [...routes, saved]);
                  if (clearSelection) updateSelection(selected.clear);
                  if (context.mounted &&
                      ModalRoute.of(context)?.isCurrent == true) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void generator() {
    int minutes = 60;
    bool culture = true;
    var mode = TransportMode.walking;
    open(
      StatefulBuilder(
        builder: (context, refresh) {
          final proposed = <int>[];
          var remaining = minutes;
          if (culture) {
            for (final place in places) {
              if (place.category == 'CULTURE' &&
                  place.minutes <= remaining &&
                  proposed.length < 20) {
                proposed.add(place.id);
                remaining -= place.minutes;
              }
            }
          }
          return Scaffold(
            appBar: AppBar(title: const Text('Tu próxima aventura')),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Explora a tu ritmo.',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 20),
                CheckboxListTile(
                  title: const Text('Cultura'),
                  value: culture,
                  onChanged: (value) => refresh(() => culture = value ?? false),
                ),
                const Text('Tiempo disponible para visitas'),
                DropdownButton<int>(
                  value: minutes,
                  items: const [
                    DropdownMenuItem(value: 60, child: Text('1 hora')),
                    DropdownMenuItem(value: 120, child: Text('2 horas')),
                    DropdownMenuItem(value: 240, child: Text('Medio día')),
                    DropdownMenuItem(value: 480, child: Text('Día completo')),
                  ],
                  onChanged: (value) => refresh(() => minutes = value!),
                ),
                _ModeSelector(
                  mode: mode,
                  onChanged: (value) => refresh(() => mode = value),
                ),
                if (proposed.isNotEmpty)
                  routeMap(proposed, mode)
                else
                  const Text(
                    'No hay paradas culturales para la selección actual.',
                  ),
                FilledButton(
                  onPressed: proposed.isEmpty
                      ? null
                      : () => preview('Mi aventura cultural', proposed, mode),
                  child: const Text('Generar mi aventura'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void storyScreen(Json story) {
    final place = story['placeId'] == null ? null : findPlace(story['placeId']);
    open(
      Scaffold(
        appBar: AppBar(title: const Text('Historia cultural')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _PlaceImage(imageUrl: story['imageUrl'], height: 220),
            Text(story['title'], style: const TextStyle(fontSize: 24)),
            Text(story['content']),
            if (story['source'] != null) Text('Fuente: ${story['source']}'),
            if (place != null) ...[
              OutlinedButton(
                onPressed: () => detail(place),
                child: const Text('Ver lugar'),
              ),
              FilledButton(
                onPressed: () => quizScreen([place]),
                child: const Text('Responder reto cultural'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void routeDetails(Map<String, dynamic> route) {
    open(
      StatefulBuilder(
        builder: (context, refresh) {
          final ids = (route['placeIds'] as List).cast<int>();
          final allVisited = ids.every(visited.contains);
          final status = route['status'] as String;
          return Scaffold(
            appBar: AppBar(title: Text(route['name'] as String)),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Progreso: ${ids.where(visited.contains).length} de ${ids.length}',
                ),
                routeMap(ids, TransportMode.fromApi(route['transportMode'])),
                for (final (index, id) in ids.indexed)
                  ListTile(
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(
                      findPlace(id)?.name ?? 'Lugar $id (fuera del catálogo)',
                    ),
                    trailing: Icon(
                      visited.contains(id)
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                    ),
                    onTap: findPlace(id) == null
                        ? null
                        : () async {
                            await detail(findPlace(id)!);
                            if (context.mounted) refresh(() {});
                          },
                  ),
                if (status == 'PENDING')
                  _ActionButton(
                    label: 'Comenzar recorrido',
                    action: () async {
                      final started = await data.startRoute(route['id']);
                      if (mounted) setState(() => route.addAll(started));
                      if (context.mounted) refresh(() {});
                    },
                  ),
                if (status == 'IN_PROGRESS')
                  _ActionButton(
                    label: 'Completar recorrido',
                    action: !allVisited
                        ? null
                        : () async {
                            final completed = await data.completeRoute(
                              route['id'],
                            );
                            if (mounted) {
                              setState(
                                () => route.addAll(completed['route'] as Json),
                              );
                            }
                            await refreshPassport();
                            if (context.mounted) refresh(() {});
                          },
                  ),
                if (status == 'COMPLETED') const Text('Recorrido completado'),
              ],
            ),
          );
        },
      ),
    );
  }

  void mapScreen() {
    final located = places
        .where((p) => p.latitude != null && p.longitude != null)
        .toList();
    open(
      Scaffold(
        appBar: AppBar(title: Text('Mapa de $communityName')),
        body: Column(
          children: [
            if (located.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Ubicación central aproximada. Los lugares del catálogo aún no tienen coordenadas verificadas.',
                ),
              ),
            Expanded(
              child: LocationMap(
                builder: (controller, location) => FlutterMap(
                  mapController: controller,
                  options: MapOptions(
                    initialCenter: located.isEmpty
                        ? const LatLng(-21.42, -64.77)
                        : LatLng(
                            located.first.latitude!,
                            located.first.longitude!,
                          ),
                    initialZoom: 13,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.raices_frontend',
                    ),
                    MarkerLayer(
                      markers: [
                        for (final p in located)
                          Marker(
                            point: LatLng(p.latitude!, p.longitude!),
                            child: IconButton(
                              tooltip: p.name,
                              icon: const Icon(Icons.place),
                              onPressed: () => detail(p),
                            ),
                          ),
                        if (location != null) currentLocationMarker(location),
                      ],
                    ),
                    const RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution('OpenStreetMap contributors'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(navigatorKey.currentContext!).pop(),
              child: const Text('Consultar lista de lugares'),
            ),
          ],
        ),
      ),
    );
  }

  void rewardsScreen() {
    open(
      _CatalogPage(
        title: 'Recompensas',
        load: data.rewards,
        empty: 'No hay recompensas disponibles.',
        content: (context, rows, refresh) => [
          _Banner(
            title: '$availablePoints puntos',
            subtitle: 'Saldo disponible',
          ),
          for (final reward in rows)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reward['title'],
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(reward['description']),
                    Text(
                      '${reward['requiredPoints']} puntos · ${reward['stock']} disponibles',
                    ),
                    if (reward['isDemo'] == true)
                      const Text('Beneficio de demostración'),
                    if (data.redemptionCode(reward['id'])
                        case final String code)
                      SelectableText('Código de canje: $code')
                    else
                      _ActionButton(
                        label: 'Canjear',
                        action: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: Text('¿Canjear ${reward['title']}?'),
                              content: Text(
                                'Se descontarán ${reward['requiredPoints']} puntos disponibles.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialog, false),
                                  child: const Text('Cancelar'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialog, true),
                                  child: const Text('Confirmar'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed != true) return;
                          final receipt = await data.redeem(reward['id']);
                          notify('Código de canje: ${receipt['code']}');
                          await refreshPassport();
                          if (context.mounted) refresh();
                        },
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void quizScreen(List<Place> locations) {
    final selectedOptions = <int, int>{};
    final results = <int, Json>{};
    open(
      _CatalogPage(
        title: 'Reto cultural',
        load: () async =>
            (await Future.wait(locations.map((p) => data.quizzes(p.id))))
                .expand((items) => items)
                .toList(),
        empty: 'No hay retos publicados para estos lugares.',
        content: (context, rows, reload) => [
          for (final quiz in rows)
            StatefulBuilder(
              builder: (context, refresh) {
                final id = quiz['id'] as int;
                final result = results[id];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quiz['question'],
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    RadioGroup<int>(
                      groupValue: selectedOptions[id],
                      onChanged: (v) {
                        if (v != null) refresh(() => selectedOptions[id] = v);
                      },
                      child: Column(
                        children: [
                          for (final entry
                              in (quiz['options'] as List)
                                  .cast<String>()
                                  .indexed)
                            RadioListTile<int>(
                              value: entry.$1,
                              title: Text(entry.$2),
                            ),
                        ],
                      ),
                    ),
                    _ActionButton(
                      label: 'Responder',
                      action: selectedOptions[id] == null
                          ? null
                          : () async {
                              final result = await data.answer(
                                id,
                                selectedOptions[id]!,
                              );
                              results[id] = result;
                              if (context.mounted) refresh(() {});
                              await refreshPassport();
                            },
                    ),
                    if (result != null)
                      Text(
                        "${result['correct'] ? 'Respuesta correcta' : 'Respuesta incorrecta'} · +${result['earnedPoints']} puntos. ${result['explanation'] ?? ''}",
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  void businessScreen() {
    final form = GlobalKey<FormState>();
    String name = '', description = '', contact = '', category = 'GASTRONOMY';
    open(
      StatefulBuilder(
        builder: (context, refresh) => Scaffold(
          appBar: AppBar(title: const Text('Tu emprendimiento')),
          body: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Tú también eres parte.',
                  style: TextStyle(fontSize: 24),
                ),
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Nombre del emprendimiento',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Introduce un nombre'
                      : null,
                  onSaved: (v) => name = v!.trim(),
                ),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  items: const [
                    DropdownMenuItem(
                      value: 'GASTRONOMY',
                      child: Text('Gastronomía'),
                    ),
                    DropdownMenuItem(
                      value: 'ACCOMMODATION',
                      child: Text('Hospedaje'),
                    ),
                    DropdownMenuItem(
                      value: 'CRAFTS',
                      child: Text('Artesanías'),
                    ),
                    DropdownMenuItem(
                      value: 'EXPERIENCE',
                      child: Text('Experiencias'),
                    ),
                  ],
                  onChanged: (v) => refresh(() => category = v!),
                  decoration: const InputDecoration(labelText: 'Categoría'),
                ),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Descripción'),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Introduce una descripción'
                      : null,
                  onSaved: (v) => description = v!.trim(),
                ),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Contacto'),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Introduce un contacto'
                      : null,
                  onSaved: (v) => contact = v!.trim(),
                ),
                const SizedBox(height: 24),
                _ActionButton(
                  label: 'Enviar solicitud',
                  action: () async {
                    if (!form.currentState!.validate()) return;
                    form.currentState!.save();
                    final result = await data.submitBusiness({
                      'communityId': communityId,
                      'name': name,
                      'description': description,
                      'contact': contact,
                      'category': category,
                    });
                    if (context.mounted &&
                        ModalRoute.of(context)?.isCurrent == true) {
                      Navigator.pop(context);
                    }
                    notify(
                      'Solicitud ${result['id']} · ${result['status'] == 'PENDING' ? 'Pendiente de revisión' : result['status']}',
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Tarija, Bolivia'),
          Text('raíces.', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 24),
          _PlaceImage(
            height: 180,
            imageUrl: communityName == 'San Lorenzo' ? sanLorenzoImage : null,
          ),
          if (communityName == 'San Lorenzo')
            SelectableText(
              sanLorenzoImageCredit,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 12),
          if (communities.length > 1)
            DropdownButton<int>(
              value: communityId,
              items: [
                for (final c in communities)
                  DropdownMenuItem<int>(value: c['id'], child: Text(c['name'])),
              ],
              onChanged: (id) => setState(() {
                communityId = id;
                selected.clear();
              }),
            ),
          _Banner(
            title: communityId == null
                ? 'Sin comunidades disponibles'
                : 'Descubre $communityName',
            subtitle: 'Cada rincón tiene una historia.',
          ),
          const SizedBox(height: 24),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar lugares',
            ),
            onChanged: (value) =>
                setState(() => search = value.trim().toLowerCase()),
          ),
          const SizedBox(height: 24),
          Text(
            'Lugares imperdibles',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (places
              .where((p) => p.name.toLowerCase().contains(search))
              .isEmpty)
            const Text('No se encontraron lugares.'),
          ...places
              .where((place) => place.name.toLowerCase().contains(search))
              .map(
                (place) => Card(
                  child: ListTile(
                    leading: _PlaceImage(
                      imageUrl: place.imageUrl,
                      height: 56,
                      width: 56,
                    ),
                    title: Text(place.name),
                    subtitle: Text(
                      '${place.minutes} min · +${place.points} puntos',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => detail(place),
                  ),
                ),
              ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: communityId == null ? null : mapScreen,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Explorar el mapa'),
          ),
          FilledButton.icon(
            onPressed: places.isEmpty ? null : builder,
            icon: const Icon(Icons.route),
            label: const Text('Crea tu propia aventura'),
          ),
        ],
      ),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Mis rutas', style: Theme.of(context).textTheme.headlineMedium),
          const Text('Cada recorrido es una nueva historia.'),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: places.isEmpty ? null : builder,
            child: const Text('Crear ruta personalizada'),
          ),
          OutlinedButton(
            onPressed: places.isEmpty ? null : generator,
            child: const Text('Generar ruta inteligente'),
          ),
          const SizedBox(height: 24),
          Text('Tus recorridos', style: Theme.of(context).textTheme.titleLarge),
          if (routes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Todavía no tienes rutas guardadas.'),
            ),
          ...routes.map(
            (route) => Card(
              child: ListTile(
                title: Text(route['name'] as String),
                subtitle: Text(
                  '${(route['placeIds'] as List).length} paradas · ${route['status']}',
                ),
                onTap: () => routeDetails(route),
              ),
            ),
          ),
        ],
      ),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Mi pasaporte',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 24),
          _Banner(
            title: '$totalPoints puntos históricos',
            subtitle: '$level · $availablePoints puntos disponibles',
          ),
          const SizedBox(height: 24),
          Text('Mis sellos', style: Theme.of(context).textTheme.titleLarge),
          ...places.map(
            (p) => ListTile(
              leading: Icon(
                visited.contains(p.id) ? Icons.verified : Icons.circle_outlined,
              ),
              title: Text(p.name),
              subtitle: Text(visited.contains(p.id) ? 'Visitado' : 'Pendiente'),
              onTap: () => detail(p),
            ),
          ),
          ListTile(
            title: const Text('Recompensas'),
            trailing: const Icon(Icons.chevron_right),
            onTap: rewardsScreen,
          ),
          ListTile(
            title: const Text('Reto cultural'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => quizScreen(places),
          ),
        ],
      ),
      ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _Banner(
            title: communityName.isEmpty
                ? 'Comunidad'
                : 'Somos $communityName.',
            subtitle: 'Nuestra tierra, nuestra gente.',
          ),
          const SizedBox(height: 16),
          const _PlaceImage(height: 180),
          const SizedBox(height: 24),
          Text(
            'Historias de nuestra tierra',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (stories.isEmpty)
            const Text('Todavía no hay historias publicadas.'),
          for (final story in stories)
            Card(
              child: ListTile(
                title: Text(story['title']),
                onTap: () => storyScreen(story),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: communityId == null ? null : businessScreen,
            child: const Text('Registrar mi emprendimiento'),
          ),
        ],
      ),
    ];
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Raíces',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: forest, surface: cream),
        scaffoldBackgroundColor: cream,
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 52),
          ),
        ),
      ),
      home: loading || loadError != null
          ? Scaffold(
              body: Center(
                child: loading
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(loadError!),
                          TextButton(
                            onPressed: load,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
              ),
            )
          : Scaffold(
              body: SafeArea(
                child: IndexedStack(index: tab, children: pages),
              ),
              bottomNavigationBar: NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (index) => setState(() => tab = index),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.explore_outlined),
                    label: 'Explorar',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.route),
                    label: 'Mis rutas',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.book_outlined),
                    label: 'Pasaporte',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.people_outline),
                    label: 'Comunidad',
                  ),
                ],
              ),
            ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.mode, required this.onChanged});
  final TransportMode mode;
  final ValueChanged<TransportMode> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: SegmentedButton<TransportMode>(
      segments: [
        for (final value in TransportMode.values)
          ButtonSegment(
            value: value,
            label: Text(value.label),
            icon: Icon(
              value == TransportMode.walking
                  ? Icons.directions_walk
                  : Icons.directions_car,
            ),
          ),
      ],
      selected: {mode},
      onSelectionChanged: (values) => onChanged(values.single),
    ),
  );
}

class _PlaceImage extends StatelessWidget {
  const _PlaceImage({
    this.imageUrl,
    required this.height,
    this.width = double.infinity,
  });

  final String? imageUrl;
  final double height;
  final double width;

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => Container(
      width: width,
      height: height,
      color: const Color(0xffe6e9dc),
      alignment: Alignment.center,
      child: Icon(
        Icons.landscape_outlined,
        color: forest.withValues(alpha: 0.65),
        size: height < 100 ? 28 : 64,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: imageUrl == null || imageUrl!.isEmpty
          ? placeholder()
          : CachedNetworkImage(
              imageUrl: imageUrl!,
              width: width,
              height: height,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder(),
              errorWidget: (_, _, _) => placeholder(),
            ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.title, required this.subtitle});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: forest,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(subtitle, style: const TextStyle(color: Colors.white)),
      ],
    ),
  );
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({required this.label, required this.action});
  final String label;
  final Future<void> Function()? action;
  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool busy = false;
  Future<void> run() async {
    if (busy || widget.action == null) return;
    setState(() => busy = true);
    try {
      await widget.action!();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy || widget.action == null ? null : run,
    child: Text(busy ? 'Enviando…' : widget.label),
  );
}

class _CatalogPage extends StatefulWidget {
  const _CatalogPage({
    required this.title,
    required this.load,
    required this.empty,
    required this.content,
  });
  final String title, empty;
  final Future<List<Json>> Function() load;
  final List<Widget> Function(BuildContext, List<Json>, VoidCallback) content;
  @override
  State<_CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<_CatalogPage> {
  late Future<List<Json>> rows = widget.load();
  void reload() => setState(() => rows = widget.load());
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: FutureBuilder<List<Json>>(
      future: rows,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ListView(
            children: [
              Text(snapshot.error.toString()),
              TextButton(onPressed: reload, child: const Text('Reintentar')),
            ],
          );
        }
        final items = snapshot.requireData;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: items.isEmpty
              ? [Text(widget.empty)]
              : widget.content(context, items, reload),
        );
      },
    ),
  );
}
