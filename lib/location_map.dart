import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class LocationMap extends StatefulWidget {
  const LocationMap({super.key, this.controller, required this.builder});

  final MapController? controller;
  final Widget Function(MapController controller, LatLng? location) builder;

  @override
  State<LocationMap> createState() => _LocationMapState();
}

class _LocationMapState extends State<LocationMap> {
  late final MapController _controller = widget.controller ?? MapController();
  LatLng? _location;
  bool _loading = false;

  Future<void> _locate() async {
    setState(() => _loading = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationServiceDisabledException();
      }
      if (!kIsWeb) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          throw const PermissionDeniedException('Permiso denegado');
        }
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      final location = LatLng(position.latitude, position.longitude);
      setState(() => _location = location);
      _controller.move(location, 16);
    } on PermissionDeniedException {
      _showError(
        'Permite el acceso a la ubicación en la configuración del dispositivo o navegador.',
      );
    } on LocationServiceDisabledException {
      _showError('Activa los servicios de ubicación del dispositivo.');
    } on TimeoutException {
      _showError(
        'No se pudo obtener la ubicación a tiempo. Inténtalo de nuevo.',
      );
    } catch (_) {
      _showError(
        'No se pudo obtener tu ubicación. Comprueba los permisos y vuelve a intentarlo.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: widget.builder(_controller, _location)),
      Positioned(
        right: 12,
        top: 12,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          shape: const CircleBorder(),
          elevation: 3,
          child: IconButton(
            tooltip: 'Mostrar mi ubicación',
            onPressed: _loading ? null : _locate,
            icon: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location),
          ),
        ),
      ),
    ],
  );
}

Marker currentLocationMarker(LatLng point) => Marker(
  point: point,
  width: 32,
  height: 32,
  child: const Tooltip(
    message: 'Tu ubicación',
    child: Icon(Icons.my_location, color: Colors.blue, size: 30),
  ),
);
