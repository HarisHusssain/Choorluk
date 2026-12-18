import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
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

class _PlaceSearchResult {
  final String title;
  final String subtitle;
  final LatLng point;

  const _PlaceSearchResult({
    required this.title,
    required this.subtitle,
    required this.point,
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
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  late LatLng _selectedPosition;
  LatLng? _currentDevicePosition;
  DeliveryZone? _matchedZone;

  String _resolvedAddress = 'Fetching exact address...';
  bool _isResolvingAddress = false;
  bool _isLocatingMe = false;

  // Search bar state
  bool _isSearchExpanded = false;
  bool _isSearchingPlaces = false;
  List<_PlaceSearchResult> _searchResults = const [];

  Timer? _geocodeDebounce;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _selectedPosition = _allowedZones.first.center;
    _matchedZone = _findMatchingZone(_selectedPosition);
    _scheduleReverseGeocode(_selectedPosition, immediate: true);
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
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

  void _scheduleReverseGeocode(LatLng pos, {bool immediate = false}) {
    _geocodeDebounce?.cancel();
    if (immediate) {
      _fetchExactAddress(pos);
      return;
    }
    setState(() => _isResolvingAddress = true);
    _geocodeDebounce = Timer(const Duration(milliseconds: 550), () {
      _fetchExactAddress(pos);
    });
  }

  Future<void> _fetchExactAddress(LatLng pos) async {
    if (!mounted) return;
    setState(() => _isResolvingAddress = true);

    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
            '?format=jsonv2'
            '&lat=${pos.latitude}'
            '&lon=${pos.longitude}'
            '&zoom=18'
            '&addressdetails=1',
      );

      final response = await http.get(
        uri,
        headers: const {
          'User-Agent': 'DeliciousStopChoorlukApp/1.0 (contact@choorluk.pk)',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 6));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final addr = (decoded['address'] as Map<String, dynamic>?) ?? {};

        final parts = <String>[
          if ((addr['house_number'] ?? '').toString().isNotEmpty)
            addr['house_number'].toString(),
          if ((addr['road'] ?? '').toString().isNotEmpty)
            addr['road'].toString(),
          if ((addr['neighbourhood'] ?? '').toString().isNotEmpty)
            addr['neighbourhood'].toString(),
          if ((addr['suburb'] ?? '').toString().isNotEmpty)
            addr['suburb'].toString(),
          if ((addr['city_district'] ?? '').toString().isNotEmpty)
            addr['city_district'].toString(),
          if ((addr['city'] ?? '').toString().isNotEmpty)
            addr['city'].toString(),
        ];

        final cleanAddress = parts.isNotEmpty
            ? parts.toSet().join(', ')
            : (decoded['display_name']?.toString() ??
            '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}');

        setState(() {
          _resolvedAddress = cleanAddress;
          _isResolvingAddress = false;
        });
        return;
      }
    } catch (_) {
      // Fallback to coordinates if offline or rate-limited
    }

    if (!mounted) return;
    setState(() {
      _resolvedAddress =
      'Pinned Location (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)})';
      _isResolvingAddress = false;
    });
  }

  void _onSearchQueryChanged(String query) {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      setState(() {
        _searchResults = const [];
        _isSearchingPlaces = false;
      });
      return;
    }

    setState(() => _isSearchingPlaces = true);
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      _searchPlaces(trimmed);
    });
  }

  Future<void> _searchPlaces(String query) async {
    try {
      // Biased toward Peshawar with Pakistan country filter
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
            '?format=jsonv2'
            '&q=${Uri.encodeComponent('$query, Peshawar')}'
            '&countrycodes=pk'
            '&viewbox=71.35,34.12,71.65,33.90'
            '&bounded=0'
            '&addressdetails=1'
            '&limit=5',
      );

      final response = await http.get(
        uri,
        headers: const {
          'User-Agent': 'DeliciousStopChoorlukApp/1.0 (contact@choorluk.pk)',
          'Accept-Language': 'en',
        },
      ).timeout(const Duration(seconds: 6));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        final parsed = <_PlaceSearchResult>[];

        for (final item in list) {
          if (item is! Map<String, dynamic>) continue;
          final lat = double.tryParse((item['lat'] ?? '').toString());
          final lon = double.tryParse((item['lon'] ?? '').toString());
          if (lat == null || lon == null) continue;

          final displayName = (item['display_name'] ?? '').toString();
          final segments = displayName
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();

          final title = segments.isNotEmpty ? segments.first : displayName;
          final subtitle = segments.length > 1
              ? segments.skip(1).take(2).join(', ')
              : '${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}';

          parsed.add(
            _PlaceSearchResult(
              title: title,
              subtitle: subtitle,
              point: LatLng(lat, lon),
            ),
          );
        }

        setState(() {
          _searchResults = parsed;
          _isSearchingPlaces = false;
        });
        return;
      }
    } catch (_) {
      // Ignore network error and clear loading spinner
    }

    if (!mounted) return;
    setState(() {
      _isSearchingPlaces = false;
    });
  }

  void _selectSearchResult(_PlaceSearchResult place) {
    _searchFocusNode.unfocus();
    setState(() {
      _searchResults = const [];
      _isSearchExpanded = false;
      _selectedPosition = place.point;
      _matchedZone = _findMatchingZone(place.point);
    });
    _mapController.move(place.point, 16.0);
    _scheduleReverseGeocode(place.point, immediate: true);
  }

  void _toggleSearchBar() {
    setState(() {
      _isSearchExpanded = !_isSearchExpanded;
      if (!_isSearchExpanded) {
        _searchResults = const [];
        _searchController.clear();
        _searchFocusNode.unfocus();
      }
    });

    if (_isSearchExpanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocusNode.requestFocus();
        }
      });
    }
  }

  Future<void> _locateMe() async {
    if (_isLocatingMe) return;
    setState(() => _isLocatingMe = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Please turn on Location / GPS to locate you.'),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () => Geolocator.openLocationSettings(),
              ),
            ),
          );
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text(
                'Location permission is required to find your current spot.',
              ),
              action: permission == LocationPermission.deniedForever
                  ? SnackBarAction(
                label: 'App Settings',
                onPressed: () => Geolocator.openAppSettings(),
              )
                  : null,
            ),
          );
        return;
      }

      final position = await  Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;
      final currentLatLng = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentDevicePosition = currentLatLng;
        _selectedPosition = currentLatLng;
        _matchedZone = _findMatchingZone(currentLatLng);
      });

      _mapController.move(currentLatLng, 16.0);
      _scheduleReverseGeocode(currentLatLng, immediate: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not fetch your current location.')),
        );
    } finally {
      if (mounted) {
        setState(() => _isLocatingMe = false);
      }
    }
  }

  void _updateSelectedPosition(LatLng newPos) {
    setState(() {
      _selectedPosition = newPos;
      _matchedZone = _findMatchingZone(newPos);
    });
    _scheduleReverseGeocode(newPos);
  }

  void _onMapTapped(TapPosition tapPosition, LatLng tappedPos) {
    if (_searchResults.isNotEmpty) {
      setState(() => _searchResults = const []);
    }
    _searchFocusNode.unfocus();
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
              initialZoom: 14.5,
              onTap: _onMapTapped,
              onPositionChanged: (MapCamera camera, bool hasGesture) {
                if (hasGesture) {
                  _updateSelectedPosition(camera.center);
                }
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
              if (_currentDevicePosition != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentDevicePosition!,
                      width: 24,
                      height: 24,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A73E8),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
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

          // Fixed Center Delivery Pin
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

          // Top Back Button, Title / Expandable Search Bar & Search Suggestions
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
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
                      const SizedBox(width: 10),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: _isSearchExpanded
                              ? Container(
                            key: const ValueKey('search_input_box'),
                            height: 44,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                  Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.search,
                                  size: 19,
                                  color: primaryRed,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    focusNode: _searchFocusNode,
                                    textInputAction: TextInputAction.search,
                                    onChanged: _onSearchQueryChanged,
                                    onSubmitted: (val) {
                                      if (val.trim().length >= 2) {
                                        _searchPlaces(val.trim());
                                      }
                                    },
                                    decoration: const InputDecoration(
                                      hintText:
                                      'Search area, street, or sector...',
                                      hintStyle: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: darkCharcoal,
                                    ),
                                  ),
                                ),
                                if (_isSearchingPlaces)
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: primaryRed,
                                    ),
                                  )
                                else
                                  GestureDetector(
                                    onTap: _toggleSearchBar,
                                    child: const Icon(
                                      Icons.close,
                                      size: 18,
                                      color: darkCharcoal,
                                    ),
                                  ),
                              ],
                            ),
                          )
                              : Align(
                            key: const ValueKey('title_and_search_row'),
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius:
                                      BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.1),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: const Text(
                                      'Pin your delivery location',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: darkCharcoal,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _toggleSearchBar,
                                  child: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.12),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.search,
                                      size: 20,
                                      color: darkCharcoal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Search Suggestions Dropdown
                  if (_isSearchExpanded && _searchResults.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 8, left: 52),
                      constraints: const BoxConstraints(maxHeight: 240),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: _searchResults.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          color: Colors.grey.shade200,
                        ),
                        itemBuilder: (context, index) {
                          final place = _searchResults[index];
                          return ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.location_on_outlined,
                              color: primaryRed,
                              size: 20,
                            ),
                            title: Text(
                              place.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: darkCharcoal,
                              ),
                            ),
                            subtitle: Text(
                              place.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            onTap: () => _selectSearchResult(place),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Google-Maps-Style "Locate me" Button Above Bottom Card
          Positioned(
            right: 16,
            bottom: 214,
            child: GestureDetector(
              onTap: _locateMe,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLocatingMe)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: primaryRed,
                        ),
                      )
                    else
                      const Icon(
                        Icons.my_location,
                        size: 18,
                        color: primaryRed,
                      ),
                    const SizedBox(width: 6),
                    const Text(
                      'Locate me',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: darkCharcoal,
                      ),
                    ),
                  ],
                ),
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
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.place_outlined,
                          size: 16,
                          color: primaryRed,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isResolvingAddress
                              ? 'Finding exact address...'
                              : _resolvedAddress,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                        isDeliverable && !_isResolvingAddress
                            ? primaryRed
                            : Colors.grey.shade400,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: isDeliverable && !_isResolvingAddress
                          ? () {
                        Navigator.pop(
                          context,
                          '$_resolvedAddress (${_matchedZone!.name})',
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
