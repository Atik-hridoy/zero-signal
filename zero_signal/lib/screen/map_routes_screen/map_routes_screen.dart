import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:zero_signal/constant/app_colors.dart';
import 'package:zero_signal/constant/app_image_path.dart';
import 'package:zero_signal/constant/app_icon_path.dart';
import 'package:zero_signal/gen/assets.gen.dart';
import 'package:zero_signal/debug/tracking_debug_utils.dart';
import 'package:zero_signal/utils/app_log/app_log.dart';
import 'package:zero_signal/widget/text_widget/text_widgets.dart';
import 'package:zero_signal/widget/text_field_widget/text_field_widget.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:flutter/gestures.dart';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:convert' as convert;
import 'package:http/http.dart' as http;

import '../save_route_details_screen/save_route_details_screen.dart';
import 'controller/map_routes_controller.dart';
import 'widget/route_card_widget.dart';
import '../../routes/app_routes.dart';

class MapRoutesScreen extends StatefulWidget {
  const MapRoutesScreen({super.key});

  @override
  State<MapRoutesScreen> createState() => _MapRoutesScreenState();
}

class _MapRoutesScreenState extends State<MapRoutesScreen>
    implements
        mapbox.OnCircleAnnotationClickListener,
        mapbox.OnPolylineAnnotationClickListener {
  String selectedMapType = 'Default';
  late mapbox.MapboxMap mapboxMap;
  final PageController _pageController = PageController();
  int currentRouteIndex = 0;
  late MapRoutesController controller;

  bool _isMapReady = false;

  // GlobalKey for map screenshot
  final GlobalKey _mapWidgetKey = GlobalKey();

  // Route display variables
  Map<String, dynamic>? selectedRoute;
  mapbox.PointAnnotationManager? pointAnnotationManager;
  mapbox.CircleAnnotationManager? circleAnnotationManager;
  mapbox.PolylineAnnotationManager? polylineAnnotationManager;
  mapbox.CircleAnnotationManager? userLocationCircleAnnotationManager;
  mapbox.PolylineAnnotationManager? trackingPolylineAnnotationManager;

  // All routes visualization
  mapbox.CircleAnnotationManager? allRoutesAnnotationManager;
  final Map<String, int> _allRoutesMarkerIdToIndex = {};
  final Map<String, int> _allRoutesPolylineIdToIndex = {};

  // Radius dropdown state
  bool isRadiusDropdownOpen = false;

  @override
  void initState() {
    super.initState();
    appLog('MapRoutesScreen initialized - using controller',
        type: LogType.info, source: 'INIT');
    controller = Get.put(MapRoutesController());

    // Listen for route data changes and display all markers
    ever(controller.routesList, (routes) {
      if (routes.isNotEmpty && _isMapReady) {
        _displayAllRoutesMarkers(routes);
      }
    });

    ever(controller.trackedPositions, (_) {
      if (!_isMapReady) return;
      _updateLiveTrackingPolyline();
    });

    ever(controller.isTracking, (isTracking) {
      if (!_isMapReady) return;
      if (isTracking != true) {
        _clearLiveTrackingPolyline();
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Initialize map settings
  Future<void> _initializeMap() async {
    try {
      // Load map style
      await mapboxMap.loadStyleURI('mapbox://styles/mapbox/streets-v12');

      // Disable compass and scale bar for cleaner look
      await mapboxMap.compass.updateSettings(
        mapbox.CompassSettings(enabled: false),
      );
      await mapboxMap.scaleBar.updateSettings(
        mapbox.ScaleBarSettings(enabled: false),
      );

      _isMapReady = true;

      // Display available routes
      if (controller.routesList.isNotEmpty) {
        _displayAllRoutesMarkers(controller.routesList);
      }
    } catch (e) {
      appLog('Error initializing map: $e', type: LogType.error, source: 'MAP');
    }
  }

  Future<void> _displayAllRoutesMarkers(
      List<Map<String, dynamic>> routes) async {
    try {
      if (!_isMapReady) return;

      // Initialize managers
      allRoutesAnnotationManager ??=
          await mapboxMap.annotations.createCircleAnnotationManager();
      polylineAnnotationManager ??=
          await mapboxMap.annotations.createPolylineAnnotationManager();

      // Clear existing
      await allRoutesAnnotationManager!.deleteAll();
      await polylineAnnotationManager!.deleteAll();

      _allRoutesMarkerIdToIndex.clear();
      _allRoutesPolylineIdToIndex.clear(); // Clear polyline mapping

      allRoutesAnnotationManager!.addOnCircleAnnotationClickListener(this);
      polylineAnnotationManager!.addOnPolylineAnnotationClickListener(
          this); // Listen to polyline clicks

      // Define a palette of distinct colors
      final List<Color> routeColors = [
        Colors.blue,
        Colors.red,
        Colors.green,
        Colors.orange,
        Colors.purple,
        Colors.teal,
        Colors.pink,
        Colors.indigo,
        Colors.brown,
        Colors.cyan,
      ];

      // Loop and draw
      for (int i = 0; i < routes.length; i++) {
        final route = routes[i];
        final initialLat = route['inital_lat'] as double?;
        final initialLng = route['inital_lng'] as double?;
        final finalLat = route['final_lat'] as double?;
        final finalLng = route['final_lng'] as double?;

        // Select color cyclically
        final Color routeColor = routeColors[i % routeColors.length];

        if (initialLat != null && initialLng != null) {
          // Draw Start Dot
          final annotation = await allRoutesAnnotationManager!.create(
            mapbox.CircleAnnotationOptions(
              geometry: mapbox.Point(
                  coordinates: mapbox.Position(initialLng, initialLat)),
              circleColor: routeColor.toARGB32(),
              circleRadius: 8.0,
              circleStrokeColor: Colors.white.toARGB32(),
              circleStrokeWidth: 2.0,
            ),
          );
          _allRoutesMarkerIdToIndex[annotation.id] = i;

          // Draw Path if destination exists
          if (finalLat != null && finalLng != null) {
            _fetchAndDrawSingleRoute(
                initialLat, initialLng, finalLat, finalLng, routeColor, i);
          }
        }
      }
      appLog('Displayed ${routes.length} route markers and paths',
          type: LogType.info, source: 'MAP');
    } catch (e) {
      appLog('Error displaying all route markers: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  /// Fetch and draw a single route path without clearing others
  Future<void> _fetchAndDrawSingleRoute(double initialLat, double initialLng,
      double finalLat, double finalLng, Color color, int index) async {
    try {
      final String mapboxAccessToken =
          'pk.eyJ1IjoibGVkZTE4IiwiYSI6ImNtZzgzcmxodDAyejIybXIzcHUyZGRyMzgifQ.jbe1XMovv8MF5TGitB9PwQ';
      final String url =
          'https://api.mapbox.com/directions/v5/mapbox/driving/$initialLng,$initialLat;$finalLng,$finalLat'
          '?access_token=$mapboxAccessToken'
          '&geometries=geojson'
          '&overview=full';

      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = convert.jsonDecode(response.body);
        final routes = data['routes'] as List;

        if (routes.isNotEmpty) {
          final geometry = routes[0]['geometry'];
          final coordinates = geometry['coordinates'] as List;

          final routeCoordinates = coordinates.map((coord) {
            return mapbox.Position(coord[0], coord[1]);
          }).toList();

          if (routeCoordinates.length > 2) {
            final routeLine = mapbox.PolylineAnnotationOptions(
              geometry: mapbox.LineString(coordinates: routeCoordinates),
              lineColor: color.withOpacity(0.8).toARGB32(),
              lineWidth: 5.0, // Increased width for easier tapping
            );

            if (polylineAnnotationManager != null) {
              final annotation =
                  await polylineAnnotationManager!.create(routeLine);
              _allRoutesPolylineIdToIndex[annotation.id] =
                  index; // Store mapping
            }
          }
        }
      }
    } catch (e) {
      appLog('Error drawing single route path: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  @override
  void onCircleAnnotationClick(mapbox.CircleAnnotation annotation) {
    final index = _allRoutesMarkerIdToIndex[annotation.id];
    if (index != null) {
      _selectRoute(index);
    }
  }

  @override
  void onPolylineAnnotationClick(mapbox.PolylineAnnotation annotation) {
    final index = _allRoutesPolylineIdToIndex[annotation.id];
    if (index != null) {
      _selectRoute(index);
    }
  }

  void _selectRoute(int index) {
    final route = controller.routesList[index];
    setState(() {
      selectedRoute = route;
      currentRouteIndex = index;
    });

    // Use post frame callback to avoid build conflicts
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageController.hasClients) {
        _pageController.jumpToPage(index);
      }
      _displayRouteOnMap(route); // Show detailed view of selected route
    });
  }

  Future<void> _updateLiveTrackingPolyline() async {
    try {
      if (!_isMapReady) return;

      final positions = controller.trackedPositions.toList(growable: false);

      trackingPolylineAnnotationManager ??=
          await mapboxMap.annotations.createPolylineAnnotationManager();

      await trackingPolylineAnnotationManager!.deleteAll();

      if (positions.length < 2) return;

      await trackingPolylineAnnotationManager!.create(
        mapbox.PolylineAnnotationOptions(
          geometry: mapbox.LineString(coordinates: positions),
          lineColor: 0xFF10B981,
          lineWidth: 4.0,
          lineOpacity: 0.9,
        ),
      );

      final last = positions.last;
      await mapboxMap.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(coordinates: last),
        ),
        mapbox.MapAnimationOptions(duration: 300),
      );
    } catch (e) {
      appLog('Error updating live tracking polyline: $e',
          type: LogType.error, source: 'TRACKING');
    }
  }

  Future<void> _clearLiveTrackingPolyline() async {
    try {
      if (trackingPolylineAnnotationManager != null) {
        await trackingPolylineAnnotationManager!.deleteAll();
      }
    } catch (e) {
      appLog('Error clearing tracking polyline: $e',
          type: LogType.error, source: 'TRACKING');
    }
  }

  Future<void> _debugDrawRandom7kmRealRoadRoute() async {
    try {
      if (!_isMapReady) return;
      if (!kDebugMode) return;

      final startLat = controller.deviceLat.value;
      final startLng = controller.deviceLng.value;

      final dest = TrackingDebugUtils.generateRandomDestinationAround(
        startLat,
        startLng,
        distanceMeters: 7000,
        seed: DateTime.now().millisecondsSinceEpoch,
      );

      appLog(
          'DEBUG demo route: start=($startLat,$startLng) dest=(${dest.lat},${dest.lng})',
          type: LogType.info,
          source: 'TRACKING');

      // Ensure managers exist
      pointAnnotationManager ??=
          await mapboxMap.annotations.createPointAnnotationManager();

      await _clearRouteFromMap();
      await _addRouteMarkers(
        startLat,
        startLng,
        dest.lat.toDouble(),
        dest.lng.toDouble(),
      );
      await _centerMapOnRoute(
        startLat,
        startLng,
        dest.lat.toDouble(),
        dest.lng.toDouble(),
      );
    } catch (e) {
      appLog('Error in debug demo route: $e',
          type: LogType.error, source: 'TRACKING');
    }
  }

  /// Center map on current location (Dhaka coordinates for demo)
  Future<void> _centerMapOnCurrentLocation() async {
    try {
      final lat = controller.deviceLat.value;
      final lng = controller.deviceLng.value;

      final camera = mapbox.CameraOptions(
        center: mapbox.Point(
          coordinates: mapbox.Position(lng, lat),
        ),
        zoom: 15.5,
      );
      await mapboxMap.flyTo(
        camera,
        mapbox.MapAnimationOptions(duration: 800),
      );

      userLocationCircleAnnotationManager ??=
          await mapboxMap.annotations.createCircleAnnotationManager();

      await userLocationCircleAnnotationManager!.deleteAll();

      await userLocationCircleAnnotationManager!.create(
        mapbox.CircleAnnotationOptions(
          geometry: mapbox.Point(
            coordinates: mapbox.Position(lng, lat),
          ),
          circleColor: const Color(0xFF2563EB).toARGB32(),
          circleRadius: 7,
          circleStrokeColor: Colors.white.toARGB32(),
          circleStrokeWidth: 2,
        ),
      );

      appLog('Current location shown on map: $lat, $lng',
          type: LogType.info, source: 'MAP');
    } catch (e) {
      appLog('Error centering map: $e', type: LogType.error, source: 'MAP');
    }
  }

  /// Display route on map
  Future<void> _displayRouteOnMap(Map<String, dynamic> routeData) async {
    try {
      appLog('=== Starting _displayRouteOnMap ===',
          type: LogType.info, source: 'MAP');

      // Clear previous route
      await _clearRouteFromMap();

      final initialLat = routeData['inital_lat'] as double?;
      final initialLng = routeData['inital_lng'] as double?;
      final finalLat = routeData['final_lat'] as double?;
      final finalLng = routeData['final_lng'] as double?;

      appLog(
          'Extracted coordinates - Initial: $initialLat, $initialLng | Final: $finalLat, $finalLng',
          type: LogType.info,
          source: 'MAP');

      if (initialLat == null ||
          initialLng == null ||
          finalLat == null ||
          finalLng == null) {
        appLog('Invalid route coordinates - one or more coordinates are null',
            type: LogType.error, source: 'MAP');
        return;
      }

      // Create annotation manager if not already created
      pointAnnotationManager ??=
          await mapboxMap.annotations.createPointAnnotationManager();
      appLog('Point annotation manager created/obtained',
          type: LogType.info, source: 'MAP');

      // Add start and end point markers
      await _addRouteMarkers(initialLat, initialLng, finalLat, finalLng);
      appLog('Route markers added', type: LogType.info, source: 'MAP');

      // Center map on route
      await _centerMapOnRoute(initialLat, initialLng, finalLat, finalLng);
      appLog('Map centered on route', type: LogType.info, source: 'MAP');

      appLog('Route displayed on map successfully',
          type: LogType.info, source: 'MAP');
    } catch (e) {
      appLog('Error displaying route on map: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  /// Add start and end markers for the route
  Future<void> _addRouteMarkers(double initialLat, double initialLng,
      double finalLat, double finalLng) async {
    try {
      appLog('=== Starting _addRouteMarkers ===',
          type: LogType.info, source: 'MAP');
      appLog(
          'PointAnnotationManager is null: ${pointAnnotationManager == null}',
          type: LogType.info,
          source: 'MAP');

      if (pointAnnotationManager == null) {
        appLog('PointAnnotationManager is null, returning early',
            type: LogType.warning, source: 'MAP');
        return;
      }

      // Create circle annotations for better visibility
      circleAnnotationManager =
          await mapboxMap.annotations.createCircleAnnotationManager();

      // Create polyline annotation for route line
      polylineAnnotationManager =
          await mapboxMap.annotations.createPolylineAnnotationManager();

      // Get real road route using Mapbox Directions API
      await _drawRealRoadRoute(initialLat, initialLng, finalLat, finalLng);

      // Start point circle (green)
      final startCircle = mapbox.CircleAnnotationOptions(
        geometry:
            mapbox.Point(coordinates: mapbox.Position(initialLng, initialLat)),
        circleColor: Colors.green.toARGB32(),
        circleRadius: 8.0,
        circleStrokeColor: Colors.white.toARGB32(),
        circleStrokeWidth: 2.0,
      );

      // End point circle (red)
      final endCircle = mapbox.CircleAnnotationOptions(
        geometry:
            mapbox.Point(coordinates: mapbox.Position(finalLng, finalLat)),
        circleColor: Colors.red.toARGB32(),
        circleRadius: 8.0,
        circleStrokeColor: Colors.white.toARGB32(),
        circleStrokeWidth: 2.0,
      );

      appLog('Creating start circle at: $initialLat, $initialLng',
          type: LogType.info, source: 'MAP');
      await circleAnnotationManager!.create(startCircle);

      appLog('Creating end circle at: $finalLat, $finalLng',
          type: LogType.info, source: 'MAP');
      await circleAnnotationManager!.create(endCircle);

      appLog('Real road route and markers created successfully',
          type: LogType.info, source: 'MAP');
    } catch (e) {
      appLog('Error in _addRouteMarkers: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  /// Draw real road route using Mapbox Directions API (same method as SpotNavigationController)
  Future<void> _drawRealRoadRoute(double initialLat, double initialLng,
      double finalLat, double finalLng) async {
    try {
      appLog('=== Getting real road route ===',
          type: LogType.info, source: 'MAP');
      appLog('From: $initialLat, $initialLng To: $finalLat, $finalLng',
          type: LogType.info, source: 'MAP');

      // Use same method as SpotNavigationController
      final String mapboxAccessToken =
          'pk.eyJ1IjoibGVkZTE4IiwiYSI6ImNtZzgzcmxodDAyejIybXIzcHUyZGRyMzgifQ.jbe1XMovv8MF5TGitB9PwQ';
      final String url =
          'https://api.mapbox.com/directions/v5/mapbox/driving/$initialLng,$initialLat;$finalLng,$finalLat'
          '?access_token=$mapboxAccessToken'
          '&geometries=geojson'
          '&overview=full';

      appLog('Directions API URL: $url', type: LogType.info, source: 'MAP');

      // Make API call using http directly (same as SpotNavigationController)
      final response = await http.get(Uri.parse(url));
      appLog('Response status: ${response.statusCode}',
          type: LogType.info, source: 'MAP');

      if (response.statusCode == 200) {
        // http.Response returns body as String, need to jsonDecode
        final data = convert.jsonDecode(response.body);
        appLog('Decoded data keys: ${data.keys.toList()}',
            type: LogType.info, source: 'MAP');

        final routes = data['routes'] as List;

        if (routes.isNotEmpty) {
          final geometry = routes[0]['geometry'];
          final coordinates = geometry['coordinates'] as List;

          appLog('Got route with ${coordinates.length} coordinate points',
              type: LogType.info, source: 'MAP');
          appLog('First 3 coordinates: ${coordinates.take(3).toList()}',
              type: LogType.info, source: 'MAP');

          // Convert coordinates to Position list (same as SpotNavigationController)
          final routeCoordinates = coordinates.map((coord) {
            return mapbox.Position(coord[0], coord[1]);
          }).toList();

          if (routeCoordinates.length > 2) {
            // Create LineString from real route coordinates
            final routeLine = mapbox.PolylineAnnotationOptions(
              geometry: mapbox.LineString(coordinates: routeCoordinates),
              lineColor:
                  0xFF10B981, // Green color like SpotNavigationController
              lineWidth: 4.0,
            );

            await polylineAnnotationManager!.create(routeLine);
            appLog(
                'Real road route drawn successfully with ${routeCoordinates.length} points - THIS IS THE ACTUAL DRIVING ROUTE!',
                type: LogType.info,
                source: 'MAP');
          } else {
            appLog(
                'Route has insufficient coordinates (${routeCoordinates.length}), falling back to straight line',
                type: LogType.warning,
                source: 'MAP');
            await _drawStraightLineFallback(
                initialLat, initialLng, finalLat, finalLng);
          }
        } else {
          appLog('No routes found in response, falling back to straight line',
              type: LogType.warning, source: 'MAP');
          await _drawStraightLineFallback(
              initialLat, initialLng, finalLat, finalLng);
        }
      } else {
        appLog(
            'API call failed with status ${response.statusCode}, falling back to straight line',
            type: LogType.warning,
            source: 'MAP');
        appLog('Response body: ${response.body}',
            type: LogType.warning, source: 'MAP');
        await _drawStraightLineFallback(
            initialLat, initialLng, finalLat, finalLng);
      }
    } catch (e) {
      appLog('Error getting real road route: $e, falling back to straight line',
          type: LogType.error, source: 'MAP');
      await _drawStraightLineFallback(
          initialLat, initialLng, finalLat, finalLng);
    }
  }

  /// Fallback to straight line if directions API fails
  Future<void> _drawStraightLineFallback(double initialLat, double initialLng,
      double finalLat, double finalLng) async {
    try {
      final routeLine = mapbox.PolylineAnnotationOptions(
        geometry: mapbox.LineString(
          coordinates: [
            mapbox.Position(initialLng, initialLat), // Start point
            mapbox.Position(finalLng, finalLat), // End point
          ],
        ),
        lineColor: Colors.red.toARGB32(),
        lineWidth: 4.0,
        lineOpacity: 0.8,
      );

      appLog(
          'Creating fallback straight line from: $initialLat, $initialLng to $finalLat, $finalLng',
          type: LogType.info,
          source: 'MAP');
      await polylineAnnotationManager!.create(routeLine);
    } catch (e) {
      appLog('Error creating fallback straight line: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  /// Clear route from map
  Future<void> _clearRouteFromMap() async {
    try {
      // Clear point annotations
      if (pointAnnotationManager != null) {
        await pointAnnotationManager!.deleteAll();
      }

      // Clear circle annotations
      if (circleAnnotationManager != null) {
        await circleAnnotationManager!.deleteAll();
      }

      // Clear polyline annotations
      if (polylineAnnotationManager != null) {
        await polylineAnnotationManager!.deleteAll();
      }

      appLog('Route cleared from map', type: LogType.info, source: 'MAP');
    } catch (e) {
      appLog('Error clearing route from map: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  /// Center map on route bounds
  Future<void> _centerMapOnRoute(double initialLat, double initialLng,
      double finalLat, double finalLng) async {
    try {
      // Calculate center point
      final centerLat = (initialLat + finalLat) / 2;
      final centerLng = (initialLng + finalLng) / 2;

      // Calculate appropriate zoom level based on distance
      final distance =
          _calculateDistance(initialLat, initialLng, finalLat, finalLng);
      double zoomLevel = 12.0;

      if (distance > 50000) {
        zoomLevel = 8.0;
      } else if (distance > 20000) {
        zoomLevel = 10.0;
      } else if (distance > 10000) {
        zoomLevel = 11.0;
      } else if (distance > 5000) {
        zoomLevel = 12.0;
      } else {
        zoomLevel = 13.0;
      }

      final camera = mapbox.CameraOptions(
        center:
            mapbox.Point(coordinates: mapbox.Position(centerLng, centerLat)),
        zoom: zoomLevel,
      );

      final animationOptions = mapbox.MapAnimationOptions(
        duration: 1000,
      );

      await mapboxMap.flyTo(camera, animationOptions);
    } catch (e) {
      appLog('Error centering map on route: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  /// Calculate distance between two points in meters
  double _calculateDistance(
      double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371000; // Earth's radius in meters

    final double dLat = _toRadians(lat2 - lat1);
    final double dLon = _toRadians(lon2 - lon1);

    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final double c = 2 * math.asin(math.sqrt(a));

    return earthRadius * c;
  }

  double _toRadians(double degrees) {
    return degrees * (3.14159265359 / 180);
  }

  /// Handle route selection
  void _onRouteSelected(Map<String, dynamic> routeData) {
    appLog('Route selected: ${routeData['title']}',
        type: LogType.info, source: 'MAP');
    appLog('Route ID: ${routeData['_id']}', type: LogType.info, source: 'MAP');
    appLog(
        'Route coordinates from API - Initial: ${routeData['inital_lat']}, ${routeData['inital_lng']} | Final: ${routeData['final_lat']}, ${routeData['final_lng']}',
        type: LogType.info,
        source: 'MAP');
    appLog('Full route data: $routeData', type: LogType.info, source: 'MAP');

    setState(() {
      selectedRoute = routeData;
    });

    _displayRouteOnMap(routeData);
  }

  /// Capture map screenshot
  Future<void> _captureMapScreenshot(Map<String, dynamic> routeData) async {
    try {
      final RenderRepaintBoundary? boundary = _mapWidgetKey.currentContext
          ?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        appLog('Could not find map widget boundary for screenshot',
            type: LogType.warning, source: 'MAP');
        return;
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);

      if (byteData != null) {
        final Uint8List pngBytes = byteData.buffer.asUint8List();

        // Save screenshot to temporary storage or pass to details screen
        appLog('Map screenshot captured for route: ${routeData['_id']}',
            type: LogType.info, source: 'MAP');

        // Store screenshot in a global variable or pass to the details screen
        // For now, we'll store it in the controller
        controller.setRouteScreenshot(routeData['_id'], pngBytes);
      }
    } catch (e) {
      appLog('Error capturing map screenshot: $e',
          type: LogType.error, source: 'MAP');
    }
  }

  @override
  Widget build(BuildContext context) {
    appLog('=== MapRoutesScreen build() called ===',
        type: LogType.info, source: 'BUILD');

    return GetBuilder<MapRoutesController>(
      builder: (controller) {
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            elevation: 0,
            backgroundColor: Colors.transparent,
            automaticallyImplyLeading: false,
            title: Row(
              children: [
                Expanded(
                  child: TextFieldWidget(
                    controller: controller.searchController,
                    hintText: 'Search in ZeroSignal',
                    fieldHeight: 40,
                    prefixIcon: const Icon(Icons.search, color: Colors.grey),
                    onChanged: (value) {
                      controller.fetchSuggestions(value);
                    },
                    onFieldSubmitted: (value) {
                      controller.searchLocation(value);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: () {
                    Get.toNamed(AppRoutes.filtersScreen);
                  },
                  child: Image.asset(
                    AppIconPath.filtaringIcon,
                    width: 65,
                    height: 65,
                  ),
                ),
              ],
            ),
          ),

          // ================= BODY =================
          body: Stack(
            children: [
              /// MAP
              Positioned.fill(
                child: RepaintBoundary(
                  key: _mapWidgetKey,
                  child: mapbox.MapWidget(
                    onMapCreated: (map) {
                      mapboxMap = map;
                      _initializeMap();
                    },
                    cameraOptions: mapbox.CameraOptions(
                      center: mapbox.Point(
                        coordinates:
                            mapbox.Position.fromJson([90.4125, 23.8103]),
                      ),
                      zoom: 12.0,
                    ),
                    gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                      Factory<OneSequenceGestureRecognizer>(
                          () => PanGestureRecognizer()),
                    }.toSet(),
                  ),
                ),
              ),

              /// SEARCH SUGGESTIONS LIST
              GetBuilder<MapRoutesController>(
                id: 'search_suggestions',
                builder: (ctrl) {
                  return Positioned(
                    top: kToolbarHeight + 10,
                    left: 15,
                    right: 15,
                    child: ctrl.searchSuggestions.isEmpty
                        ? const SizedBox.shrink()
                        : Material(
                            elevation: 5,
                            borderRadius: BorderRadius.circular(10),
                            color: Colors.white,
                            child: ListView.builder(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              physics: const ClampingScrollPhysics(),
                              itemCount: ctrl.searchSuggestions.length,
                              itemBuilder: (context, index) {
                                final suggestion = ctrl.searchSuggestions[index];
                                return ListTile(
                                  leading: const Icon(
                                    Icons.location_on,
                                    color: AppColor.blackColor,
                                    size: 20,
                                  ),
                                  title: Text(
                                    suggestion['place_name'] ?? '',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  onTap: () async {
                                    ctrl.searchController.text =
                                        suggestion['place_name'];
                                    await ctrl.searchLocation(
                                        suggestion['place_name']);

                                    // Move camera to searched location
                                    if (ctrl.searchedLatitude.value != null &&
                                        ctrl.searchedLongitude.value != null) {
                                      await mapboxMap.flyTo(
                                        mapbox.CameraOptions(
                                          center: mapbox.Point(
                                            coordinates: mapbox.Position(
                                              ctrl.searchedLongitude.value!,
                                              ctrl.searchedLatitude.value!,
                                            ),
                                          ),
                                          zoom: 14.0,
                                        ),
                                        mapbox.MapAnimationOptions(
                                            duration: 2000),
                                      );
                                    }
                                  },
                                );
                              },
                            ),
                          ),
                  );
                },
              ),

              /// MAP TYPE BUTTON
              Positioned(
                top: kToolbarHeight + 50.h,
                right: 20,
                child: InkWell(
                  onTap: _showMapTypeBottomSheet,
                  child: Image.asset(
                    AppIconPath.choiceMap,
                    width: 40,
                    height: 40,
                  ),
                ),
              ),

              /// FLOATING BUTTONS
              Positioned(
                bottom: 350.h,
                right: 20,
                child: Column(
                  children: [
                    FloatingActionButton(
                      mini: true,
                      heroTag: "map_btn1",
                      backgroundColor: Colors.transparent,
                      onPressed: _centerMapOnCurrentLocation,
                      child: Image.asset(AppIconPath.mapIcon),
                    ),
                    const SizedBox(height: 10),
                    GestureDetector(
                      key: const Key('map_btn2_longpress_area'),
                      onLongPress:
                          kDebugMode ? _debugDrawRandom7kmRealRoadRoute : null,
                      child: Obx(
                        () => FloatingActionButton(
                          key: const Key('map_btn2_fab'),
                          mini: true,
                          heroTag: "map_btn2",
                          backgroundColor: Colors.transparent,
                          onPressed: () async {
                            if (controller.isTracking.value) {
                              final tracked = controller.trackedPositions
                                  .toList(growable: false);
                              await controller.stopTracking();

                              if (tracked.isNotEmpty) {
                                final start = tracked.first;
                                final end = tracked.length >= 2
                                    ? tracked.last
                                    : tracked.first;
                                Get.toNamed(
                                  AppRoutes.shareRouteScreen,
                                  arguments: {
                                    'startLat': start.lat.toDouble(),
                                    'startLng': start.lng.toDouble(),
                                    'endLat': end.lat.toDouble(),
                                    'endLng': end.lng.toDouble(),
                                  },
                                );
                              } else {
                                Get.toNamed(AppRoutes.shareRouteScreen);
                              }
                            } else {
                              await controller.startTracking();
                              if (controller.isTracking.value) {
                                await _centerMapOnCurrentLocation();
                              }
                            }
                          },
                          child: controller.isTracking.value
                              ? Container(
                                  width: 40.w,
                                  height: 40.w,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.red,
                                  ),
                                  child: const Icon(
                                    Icons.stop,
                                    color: Colors.white,
                                  ),
                                )
                              : Image.asset(
                                  Assets.icons.addGreenbutton.path,
                                  width: 40.w,
                                  height: 40.w,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              /// RADIUS DROPDOWN - Top Left Corner
              Positioned(
                top: kToolbarHeight + 50.h,
                left: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Radius toggle button
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          isRadiusDropdownOpen = !isRadiusDropdownOpen;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.radar,
                                size: 16, color: AppColor.backgroundColor),
                            const SizedBox(width: 6),
                            Obx(() => controller.isLoading.value
                                ? SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                          AppColor.backgroundColor),
                                    ),
                                  )
                                : Text(
                                    '${(controller.currentRadiusInMeters.value / 1000).toStringAsFixed(1)} km',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColor.backgroundColor,
                                    ),
                                  )),
                            const SizedBox(width: 6),
                            Icon(
                              isRadiusDropdownOpen
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              color: Colors.grey.shade600,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Expandable radius slider - positioned to the left
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      margin: const EdgeInsets.only(top: 8),
                      width: isRadiusDropdownOpen ? 200 : 0,
                      height: isRadiusDropdownOpen ? 180 : 0,
                      child: isRadiusDropdownOpen
                          ? Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.1),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Search Radius',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      const Spacer(),
                                      Obx(() => controller.isLoading.value
                                          ? Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppColor.backgroundColor
                                                    .withOpacity(0.1),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                'Updating...',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color:
                                                      AppColor.backgroundColor,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink()),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Obx(() => SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          activeTrackColor:
                                              controller.isLoading.value
                                                  ? Colors.grey.shade400
                                                  : AppColor.backgroundColor,
                                          inactiveTrackColor:
                                              Colors.grey.shade300,
                                          thumbColor: controller.isLoading.value
                                              ? Colors.grey.shade400
                                              : AppColor.backgroundColor,
                                          overlayColor: AppColor.backgroundColor
                                              .withOpacity(0.2),
                                          thumbShape:
                                              const RoundSliderThumbShape(
                                                  enabledThumbRadius: 6),
                                          trackHeight: 3,
                                        ),
                                        child: Slider(
                                          value: controller
                                                  .currentRadiusInMeters.value /
                                              1000, // Convert to km for display
                                          min: 0.5,
                                          max: 30.0,
                                          divisions:
                                              59, // 0.5 km steps (30 - 0.5 = 29.5, *2 = 59)
                                          onChanged: controller.isLoading.value
                                              ? null
                                              : controller
                                                  .updateRadiusFromSlider,
                                        ),
                                      )),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '0.5 km',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      Text(
                                        '30 km',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),

              /// ROUTE CARDS
              if (selectedRoute != null)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: SizedBox(
                      height: 240,
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: controller.routesList.length,
                        onPageChanged: (index) {
                          appLog('PageView changed to index: $index',
                              type: LogType.info, source: 'PAGEVIEW');
                          setState(() => currentRouteIndex = index);
                          // Update map when card is changed
                          if (controller.routesList.isNotEmpty) {
                            _onRouteSelected(controller.routesList[index]);
                          }
                        },
                        itemBuilder: (context, index) {
                          appLog(
                              'Building RouteCard for index: $index, total routes: ${controller.routesList.length}',
                              type: LogType.info,
                              source: 'PAGEVIEW');
                          return RouteCard(
                            routeData: controller.routesList[index],
                            onTap: () {
                              // First update the map to show this specific route
                              _onRouteSelected(controller.routesList[index]);

                              // Then capture screenshot before navigating
                              Future.delayed(Duration(milliseconds: 500), () {
                                _captureMapScreenshot(
                                        controller.routesList[index])
                                    .then((_) {
                                  // Navigate to route details when card is tapped
                                  final routeId = controller.routesList[index]
                                      ['_id'] as String?;
                                  final screenshot = controller
                                      .getRouteScreenshot(routeId ?? '');
                                  if (routeId != null) {
                                    Get.to(() => SaveRouteDetailsScreen(
                                          routeId: routeId,
                                          routeData:
                                              controller.routesList[index],
                                          mapScreenshot: screenshot,
                                        ));
                                  }
                                });
                              });
                            },
                            onSave: () {},
                            onPlace: () {},
                          );
                        },
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showMapTypeBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => MapTypeBottomSheet(
        selectedMapType: selectedMapType,
        onMapTypeSelected: (type) {
          setState(() {
            selectedMapType = type;
          });
          appLog('Selected Map Type: $type',
              type: LogType.info, source: 'MAP'); // Debug purpose
        },
      ),
    );
  }
}

class MapTypeBottomSheet extends StatefulWidget {
  final String selectedMapType;
  final Function(String) onMapTypeSelected;

  const MapTypeBottomSheet({
    super.key,
    required this.selectedMapType,
    required this.onMapTypeSelected,
  });

  @override
  State<MapTypeBottomSheet> createState() => _MapTypeBottomSheetState();
}

class _MapTypeBottomSheetState extends State<MapTypeBottomSheet> {
  String selectedType = '';

  @override
  void initState() {
    super.initState();
    selectedType = widget.selectedMapType;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 50),
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: AppColor.creamBackgroundColor,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const TextWidget(
                text: 'Map Type',
                fontColor: AppColor.darkGray500,
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Icon(
                  Icons.close,
                  color: Colors.black54,
                  size: 24,
                ),
              ),
            ],
          ),

          const SizedBox(height: 30),

          // Map Type Options
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildMapTypeOption(
                'Default',
                AppImagePath.normalMap,
                Icons.map_outlined,
              ),
              _buildMapTypeOption(
                'Satellite',
                AppImagePath.roadMap,
                Icons.satellite_alt,
              ),
              _buildMapTypeOption(
                'Terrain',
                AppImagePath.mountainMap,
                Icons.terrain,
              ),
            ],
          ),

          const SizedBox(height: 30),

          // Bottom indicator
          Container(
            width: 60,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildMapTypeOption(
      String type, String imagePath, IconData fallbackIcon) {
    final bool isSelected = selectedType == type;

    return GestureDetector(
      onTap: () {
        setState(() {
          selectedType = type;
        });
        widget.onMapTypeSelected(type);
        Navigator.pop(context);
      },
      child: Column(
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? AppColor.backgroundColor : Colors.grey,
                width: isSelected ? 3 : 3,
              ),
              color: AppColor.creamBackgroundColor,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Image.asset(
                  imagePath,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.red,
                      child: Icon(
                        fallbackIcon,
                        size: 40,
                        color: Colors.yellow,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextWidget(
            text: type,
            fontColor: isSelected ? AppColor.backgroundColor : Colors.black87,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ],
      ),
    );
  }
}