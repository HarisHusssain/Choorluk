import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class DeliveryZone {
  final String name;
  final LatLng center;
  final double radiusMeters;

  const DeliveryZone({
    required this.name,
    required this.center,
    required this.radiusMeters,
  });
}

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const Color darkCharcoal = Color(0xFF1C1815);
  static const Color primaryRed = Color(0xFFD81330);

  final List<DeliveryZone> _allowedZones = const [
    DeliveryZone(
      name: 'University Town & Tehkal',
      center: LatLng(33.9985, 71.4980),
      radiusMeters: 2500,
    ),
    DeliveryZone(
      name: 'Hayatabad',
      center: LatLng(33.9822, 71.4326),
      radiusMeters: 3500,
    ),
    DeliveryZone(
      name: 'Saddar & Cantt',
      center: LatLng(34.0050, 71.5436),
      radiusMeters: 2000,
    ),
  ];

  final MapController _mapController = MapController();
  late LatLng _selectedPosition;
  DeliveryZone? _matchedZone;

  @override
  void initState() {
    super.initState();
    _selectedPosition = _allowedZones.first.center;
    _matchedZone = _findMatchingZone(_selectedPosition);
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  double _calculateDistanceMeters(LatLng p1, LatLng p2) {
    const double earthRadius = 6371000;
    final double dLat = (p2.latitude - p1.latitude) * pi / 180;
    final double dLon = (p2.longitude - p1.longitude) * pi / 180;

    final double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(p1.latitude * pi / 180) *
            cos(p2.latitude * pi / 180) *
            sin(dLon / 2) *
            sin(dLon / 2);

    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  DeliveryZone? _findMatchingZone(LatLng point) {
    for (final zone in _allowedZones) {
      if (_calculateDistanceMeters(point, zone.center) <= zone.radiusMeters) {
        return zone;
      }
    }
    return null;
  }

  void _updateSelectedPosition(LatLng newPos) {
    setState(() {
      _selectedPosition = newPos;
      _matchedZone = _findMatchingZone(newPos);
    });
  }

  void _onMapTapped(TapPosition tapPosition, LatLng tappedPos) {
    _mapController.move(tappedPos, _mapController.camera.zoom);
    _updateSelectedPosition(tappedPos);
  }

  List<CircleMarker> _buildZoneCircles() {
    return _allowedZones.map((zone) {
      return CircleMarker(
        point: zone.center,
        radius: zone.radiusMeters,
        useRadiusInMeter: true,
        color: primaryRed.withValues(alpha: 0.12),
        borderColor: primaryRed,
        borderStrokeWidth: 2,
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDeliverable = _matchedZone != null;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _selectedPosition,
              initialZoom: 13.5,
              onTap: _onMapTapped,
              onPositionChanged: (MapCamera camera, bool hasGesture) {
                _updateSelectedPosition(camera.center);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.delicious_stop',
                errorTileCallback: (tile, error, stackTrace) {
                  debugPrint('Tile load error: $error');
                },
              ),
              CircleLayer(
                circles: _buildZoneCircles(),
              ),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution(
                    'OpenStreetMap contributors',
                    onTap: () {},
                  ),
                ],
              ),
            ],
          ),

          // Fixed Center Pin
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 36),
                child: Icon(
                  Icons.location_on,
                  color: primaryRed,
                  size: 44,
                ),
              ),
            ),
          ),

          // Top Back Button & Title
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new,
                        size: 16,
                        color: darkCharcoal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Text(
                      'Pin your delivery location',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: darkCharcoal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom Status Card & Confirm Button
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isDeliverable
                            ? Icons.check_circle
                            : Icons.error_outline,
                        color: isDeliverable ? Colors.green : primaryRed,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isDeliverable
                              ? 'Delivery available in ${_matchedZone!.name}'
                              : 'Outside delivery area — move pin inside a red zone',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDeliverable ? darkCharcoal : primaryRed,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Coordinates: ${_selectedPosition.latitude.toStringAsFixed(4)}, ${_selectedPosition.longitude.toStringAsFixed(4)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                        isDeliverable ? primaryRed : Colors.grey.shade400,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: isDeliverable
                          ? () {
                        Navigator.pop(
                          context,
                          '${_matchedZone!.name} (${_selectedPosition.latitude.toStringAsFixed(4)}, ${_selectedPosition.longitude.toStringAsFixed(4)})',
                        );
                      }
                          : null,
                      child: const Text(
                        'Confirm delivery location',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}