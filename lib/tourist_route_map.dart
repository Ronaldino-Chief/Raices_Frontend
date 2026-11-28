import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'raices_data.dart';
import 'routing_service.dart';
import 'location_map.dart';

class TouristRouteMap extends StatefulWidget {
  const TouristRouteMap({
    super.key,
    required this.stops,
    required this.mode,
    required this.service,
  });

  // A missing catalogue entry still occupies its original stop number.
  final List<Place?> stops;
  final TransportMode mode;
  final RoutingService service;

  @override
  State<TouristRouteMap> createState() => _TouristRouteMapState();
}

class _TouristRouteMapState extends State<TouristRouteMap> {
  Timer? _debounce;
  int _revision = 0;
  TouristPath? _path;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(TouristRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != oldWidget.mode ||
        widget.service != oldWidget.service ||
        !listEquals(oldWidget.stops, widget.stops)) {
      _schedule();
    }
  }

  void _schedule() {
    _debounce?.cancel();
    final revision = ++_revision;
    _path = null;
    final points = widget.stops
        .map((p) => p?.coordinates)
        .whereType<LatLng>()
        .toList();
    if (points.length < 2 || points.length != widget.stops.length) return;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final path = await widget.service.calculate(points, widget.mode);
      if (mounted && revision == _revision) setState(() => _path = path);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final missing = <String>[];
    final markers = <Marker>[];
    final colors = Theme.of(context).colorScheme;
    for (final (index, place) in widget.stops.indexed) {
      final point = place?.coordinates;
      if (point == null) {
        missing.add(
          '${index + 1}. ${place?.name ?? 'Lugar fuera del catálogo'}',
        );
      } else {
        markers.add(
          Marker(
            point: point,
            width: 32,
            height: 32,
            child: Tooltip(
              message: 'Parada ${index + 1} · ${place!.name}',
              child: CircleAvatar(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                child: Text('${index + 1}'),
              ),
            ),
          ),
        );
      }
    }
    final path = _path;
    final visitMinutes = widget.stops.whereType<Place>().fold(
      0,
      (sum, p) => sum + p.minutes,
    );
    final travelMinutes = ((path?.duration.inSeconds ?? 0) / 60).ceil();
    final km = (path?.kilometers ?? 0).toStringAsFixed(2).replaceAll('.', ',');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (markers.isNotEmpty) _RouteCanvas(markers: markers, path: path),
        const SizedBox(height: 8),
        if (missing.isNotEmpty)
          Text(
            'Faltan coordenadas para calcular el recorrido completo. Paradas sin ubicación: ${missing.join(', ')}.',
          )
        else if (widget.stops.isEmpty)
          const Text('Selecciona paradas para ver el recorrido.')
        else if (widget.stops.length > 1 && path == null) ...[
          const LinearProgressIndicator(),
          const Text('Calculando recorrido…'),
        ] else ...[
          if (path?.warning != null) ...[
            Text(
              'Ruta aproximada · línea recta entre paradas',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(path!.warning!),
          ],
          Text(
            '${widget.mode.label} · $km km · $travelMinutes min de traslado',
          ),
          if (path != null &&
              path.warning == null &&
              widget.mode == TransportMode.walking)
            const Text(
              'Tiempo a pie estimado sobre una ruta para vehículos; puede no incluir senderos peatonales.',
            ),
          Text(
            '${visitMinutes + travelMinutes} min en total · $visitMinutes min de visita',
          ),
          if (path?.warning != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(_schedule),
                child: const Text('Reintentar trazado'),
              ),
            ),
        ],
      ],
    );
  }
}

class _RouteCanvas extends StatefulWidget {
  const _RouteCanvas({required this.markers, required this.path});
  final List<Marker> markers;
  final TouristPath? path;
  @override
  State<_RouteCanvas> createState() => _RouteCanvasState();
}

class _RouteCanvasState extends State<_RouteCanvas> {
  final _controller = MapController();
  CameraFit get _fit => CameraFit.bounds(
    bounds: LatLngBounds.fromPoints([
      for (final m in widget.markers) m.point,
      ...?widget.path?.points,
    ]),
    padding: const EdgeInsets.all(34),
    maxZoom: 17,
  );

  @override
  void didUpdateWidget(_RouteCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        !listEquals(
          [for (final m in oldWidget.markers) m.point],
          [for (final m in widget.markers) m.point],
        )) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.fitCamera(_fit);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.path;
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 240,
        child: LocationMap(
          controller: _controller,
          builder: (controller, location) => FlutterMap(
            mapController: controller,
            options: MapOptions(initialCameraFit: _fit),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.raices_frontend',
              ),
              if (path != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: path.points,
                      color: path.warning == null
                          ? colors.primary
                          : colors.tertiary,
                      strokeWidth: 4,
                      pattern: path.warning == null
                          ? const StrokePattern.solid()
                          : StrokePattern.dashed(segments: const [8, 6]),
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  ...widget.markers,
                  if (location != null) currentLocationMarker(location),
                ],
              ),
              RichAttributionWidget(
                attributions: [
                  const TextSourceAttribution('OpenStreetMap contributors'),
                  if (path != null && path.warning == null)
                    const TextSourceAttribution('OSRM'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
