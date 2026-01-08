import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get/get.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:dio/dio.dart';
import '../../../repository/spot_repository.dart';
import '../../../repository/route_repository/route_repository.dart';
import '../../../repository/activity_repository.dart';
import '../../../routes/app_routes.dart';
import '../../../utils/app_log/app_log.dart';
import '../../../constants/mapbox_endpoints.dart';
import '../../../service/offline_map_service.dart';

class PointAnnotationClickListener
    implements mapbox.OnPointAnnotationClickListener {
  final HomeScreenController controller;

  PointAnnotationClickListener(this.controller);

  @override
  void onPointAnnotationClick(mapbox.PointAnnotation annotation) {
    controller.onPointAnnotationTap(annotation);
  }
}

class HomeScreenController extends GetxController {
  late mapbox.MapWidget mapWidget;
  late mapbox.MapboxMap mapboxMap;
  geo.Position? currentPosition;
  final TextEditingController searchController = TextEditingController();
  
  // Store searched location separately from current GPS location
  double? searchedLatitude;
  double? searchedLongitude;
  
  // Radius control (in KM)
  final TextEditingController radiusController =
      TextEditingController(text: '2');
  double currentRadiusInKm = 2.0; // Radius in KM (API expects KM)
  Timer? _radiusDebounceTimer;

  final String mapboxAccessToken =
      'pk.eyJ1IjoibGVkZTE4IiwiYSI6ImNtZzgzcmxodDAyejIybXIzcHUyZGRyMzgifQ.jbe1XMovv8MF5TGitB9PwQ';

  List<dynamic> searchSuggestions = [];
  bool isSearching = false;

  // Offline map properties
  final OfflineMapService _offlineMapService = OfflineMapService();
  bool isOfflineMapAvailable = false;
  bool useOfflineMap = false;
  double downloadProgress = 0.0;
  bool isDownloading = false;
  final String offlineRegionId = "dhaka_region";

  // Spot related properties
  final SpotRepository _spotRepository = SpotRepository();
  List<SpotCoordinateModel> nearbySpots = [];
  bool isLoadingSpots = false;
  mapbox.PointAnnotationManager? pointAnnotationManager;
  Map<String, SpotCoordinateModel> markerSpotMap =
      {}; // Map to store spot data by marker ID
  
  // Route related properties
  final RouteRepository _routeRepository = RouteRepository();
  List<dynamic> nearbyRoutes = [];
  bool isLoadingRoutes = false;
  
  // Activity related properties
  final ActivityRepository _activityRepository = ActivityRepository();
  List<dynamic> nearbyActivities = [];
  bool isLoadingActivities = false;
  
  // Tab management
  int selectedTabIndex = 0; // 0: Spots, 1: Routes, 2: Activities
  
  // Searched location marker
  mapbox.PointAnnotation? searchedLocationMarker;
  String? searchedLocationName;

  // Map style URIs
  static const String defaultStyleUri = 'mapbox://styles/mapbox/streets-v12';
  static const String satelliteStyleUri =
      'mapbox://styles/lede18/cmg91jkk3000r01sf8m1r29ky';
  static const String terrainStyleUri =
      'mapbox://styles/lede18/cmg91k73u000s01qo5ye4bl7q';

  // Current selected map type
  String selectedMapType = 'OutDoor';
  List<mapbox.Point> markerList = [
    mapbox.Point(
        coordinates: mapbox.Position.fromJson(
            [23.77946286151694, 90.40031401135806])), // San Francisco

// New York
  ];

  /// Update search radius and fetch spots
  void updateRadius(String kmValue) {
    if (_radiusDebounceTimer?.isActive ?? false) _radiusDebounceTimer!.cancel();
    _radiusDebounceTimer = Timer(const Duration(milliseconds: 800), () {
      appLog('DEBUG: Input radius value: "$kmValue"');
      if (kmValue.isEmpty) return;
      final double? km = double.tryParse(kmValue);
      if (km != null && km > 0) {
        currentRadiusInKm = km; // User requested KM
        appLog(
            'DEBUG: Radius updated to $currentRadiusInKm KM. Fetching spots...');
        fetchNearbySpots();
      } else {
        appLog('DEBUG: Invalid radius input');
      }
    });
  }

  Future<void> getUserLocation() async {
    bool serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Get.snackbar(
        "Location Service Disabled",
        "Please enable location services in your device settings.",
        snackPosition: SnackPosition.BOTTOM,
        duration: Duration(seconds: 3),
      );
      return;
    }

    geo.LocationPermission permission = await geo.Geolocator.checkPermission();

    if (permission == geo.LocationPermission.deniedForever) {
      // Permission permanently denied - open app settings
      if (permission == geo.LocationPermission.deniedForever) {
        // Permission permanently denied - open app settings
        Fluttertoast.showToast(
          msg:
              "Location permission is permanently denied. Please enable it in app settings.",
          backgroundColor: Colors.red,
          textColor: Colors.white,
          toastLength: Toast.LENGTH_LONG,
        );
        return;
      }
      return;
    }

    if (permission == geo.LocationPermission.denied) {
      permission = await geo.Geolocator.requestPermission();
      if (permission == geo.LocationPermission.denied) {
        Fluttertoast.showToast(
          msg:
              "Location permission is required to show your location on the map.",
          backgroundColor: Colors.red,
          textColor: Colors.white,
        );
        return;
      }

      if (permission == geo.LocationPermission.deniedForever) {
        Fluttertoast.showToast(
          msg:
              "Location permission is permanently denied. Please enable it in app settings.",
          backgroundColor: Colors.red,
          textColor: Colors.white,
          toastLength: Toast.LENGTH_LONG,
        );
        return;
      }
    }

    try {
      currentPosition = await geo.Geolocator.getCurrentPosition(
        locationSettings: geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );
      update();
    } catch (e) {
      Fluttertoast.showToast(
        msg: "Failed to get location: $e",
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
    }
  }

  late mapbox.Point markerPoint;

  /// Load marker icon from assets and register it in map style
  Future<void> _loadMarkerIcon() async {
    try {
      // Load the marker image from assets
      final ByteData data = await rootBundle.load('assets/icons/location.png');
      final uint8List = data.buffer.asUint8List();

      // Decode the image to get its actual dimensions
      final image = await decodeImageFromList(uint8List);

      // Create MbxImage with actual image dimensions
      final mbxImage = mapbox.MbxImage(
        width: image.width,
        height: image.height,
        data: uint8List,
      );

      // Add the image to the map style
      await mapboxMap.style.addStyleImage(
        "custom-marker",
        1.0,
        mbxImage,
        false,
        [],
        [],
        null,
      );
    } catch (e) {
      appLog('Failed to load marker icon: $e');
    }
  }

  Future<void> onMapCreated(mapbox.MapboxMap controller) async {
    mapboxMap = controller;

    await getUserLocation();

    // Set style to streets-v12 which has marker-15 sprite
    try {
      await mapboxMap.loadStyleURI('mapbox://styles/mapbox/streets-v12');
    } catch (e) {
      appLog('Failed to load style: $e');
    }

    // Wait longer for style to load completely
    await Future.delayed(Duration(seconds: 2));

    // Load marker icon
    await _loadMarkerIcon();

    // Create point annotation manager for markers
    try {
      pointAnnotationManager =
          await mapboxMap.annotations.createPointAnnotationManager();

      // Add tap listener for markers
      final listener = PointAnnotationClickListener(this);
      pointAnnotationManager?.addOnPointAnnotationClickListener(listener);
    } catch (e) {
      appLog('Failed to add annotation listener: $e');
    }

    if (currentPosition != null) {
      await mapboxMap.setCamera(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position.fromJson([
              currentPosition!.longitude,
              currentPosition!.latitude,
            ]),
          ),
          zoom: 14.0,
        ),
      );

      await mapboxMap.location.updateSettings(
        mapbox.LocationComponentSettings(
          enabled: true,
          pulsingEnabled: true,
          showAccuracyRing: true,
        ),
      );

      await mapboxMap.compass.updateSettings(
        mapbox.CompassSettings(
          enabled: true,
          position: mapbox.OrnamentPosition.TOP_RIGHT,
          marginTop: 56.0 + 50.0 + 40.0 + 10.0,
          marginRight: 20.0,
          clickable: true,
          fadeWhenFacingNorth: false,
        ),
      );

      // Disable scale bar
      await mapboxMap.scaleBar.updateSettings(
        mapbox.ScaleBarSettings(
          enabled: false,
        ),
      );

      // Fetch nearby spots when map is ready
      await fetchNearbySpots();
    }
  }

  /// Fetch nearby spots from API
  Future<void> fetchNearbySpots() async {
    // Use searched location if available, otherwise use current GPS location
    double? latitude = searchedLatitude ?? currentPosition?.latitude;
    double? longitude = searchedLongitude ?? currentPosition?.longitude;

    if (latitude == null || longitude == null) {
      Fluttertoast.showToast(
        msg: "Location not available. Please enable GPS or search a location.",
        backgroundColor: Colors.orange,
        textColor: Colors.white,
      );
      return;
    }

    isLoadingSpots = true;
    update();

    try {
      // Debug: Log the exact coordinates being used
      bool isSearchedLocation = searchedLatitude != null;
      appLog('=== FETCH NEARBY SPOTS ===', type: LogType.info);
      appLog('Source: ${isSearchedLocation ? "SEARCHED LOCATION" : "GPS LOCATION"}', type: LogType.info);
      appLog('Latitude: $latitude', type: LogType.info);
      appLog('Longitude: $longitude', type: LogType.info);
      appLog('Radius: $currentRadiusInKm km', type: LogType.info);
      
      if (isSearchedLocation) {
        appLog('Searched Location Name: $searchedLocationName', type: LogType.info);
      }
      
      final spots = await _spotRepository.fetchSpotsByCoordinates(
        latitude: latitude,
        longitude: longitude,
        radius: currentRadiusInKm,
      );

      if (spots != null && spots.isNotEmpty) {
        nearbySpots = spots;
        appLog('✅ Found ${spots.length} spots from API', type: LogType.info);
        for (int i = 0; i < spots.length; i++) {
          appLog(
              'Spot $i: ${spots[i].title} at (${spots[i].latitude}, ${spots[i].longitude})',
              type: LogType.info);
        }
        await _addSpotMarkersToMap();

        String locationName = searchedLatitude != null 
            ? "searched location ($searchedLocationName)" 
            : "your current location";
        
        Fluttertoast.showToast(
          msg:
              "Found ${spots.length} nearby spots near $locationName in ${currentRadiusInKm}km radius",
          backgroundColor: Colors.green,
          textColor: Colors.white,
        );
      } else {
        nearbySpots = []; // Clear if null or empty
        String errorMsg = _spotRepository.errorMessage.isNotEmpty
            ? _spotRepository.errorMessage
            : "No spots found in this area";
        
        appLog('⚠️ No spots found. Error: $errorMsg', type: LogType.warning);
        
        Fluttertoast.showToast(
          msg: errorMsg,
          backgroundColor: Colors.orange,
          textColor: Colors.white,
        );
      }
    } catch (e) {
      appLog('❌ Exception in fetchNearbySpots: $e', type: LogType.error);
      Fluttertoast.showToast(
        msg: "Error fetching spots: $e",
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
    } finally {
      isLoadingSpots = false;
      update();
    }
  }

  /// Add spot markers to the map
  Future<void> _addSpotMarkersToMap() async {
    appLog('DEBUG: _addSpotMarkersToMap called');
    appLog('DEBUG: pointAnnotationManager: $pointAnnotationManager');
    appLog('DEBUG: nearbySpots.length: ${nearbySpots.length}');

    if (pointAnnotationManager == null) {
      appLog('ERROR: pointAnnotationManager is null!');
      return;
    }

    if (nearbySpots.isEmpty) {
      appLog('WARNING: nearbySpots is empty!');
      return;
    }

    try {
      // Clear existing markers and spot map
      await pointAnnotationManager!.deleteAll();
      markerSpotMap.clear();
      appLog('DEBUG: Cleared existing markers');

      // Add markers for each spot
      for (final spot in nearbySpots) {
        appLog(
            'DEBUG: Adding marker for: ${spot.title} at (${spot.latitude}, ${spot.longitude})');

        try {
          final annotation = await pointAnnotationManager!.create(
            mapbox.PointAnnotationOptions(
              geometry: mapbox.Point(
                coordinates:
                    mapbox.Position.fromJson([spot.longitude, spot.latitude]),
              ),
              iconImage: "custom-marker", // Use the custom marker we loaded
              iconSize: 1.0,
              textField: spot.title,
              textSize: 12,
              textOffset: [0, 2.0],
              textColor: Colors.black.toARGB32(),
            ),
          );

          // Store spot data with marker ID
          markerSpotMap[annotation.id] = spot;
          appLog('DEBUG: Stored spot data for marker: ${annotation.id}');
        } catch (markerError) {
          appLog(
              'ERROR: Failed to create marker for ${spot.title}: $markerError');
        }
      }
      appLog(
          'DEBUG: Successfully added ${nearbySpots.length} markers to the map');

      // Move camera to the first spot so markers are visible even if user is far away.
      final first = nearbySpots.first;
      await mapboxMap.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates:
                mapbox.Position.fromJson([first.longitude, first.latitude]),
          ),
          zoom: 14,
        ),
        mapbox.MapAnimationOptions(duration: 2000),
      );
    } catch (e) {
      appLog('Error adding spot markers: $e');
    }
  }

  /// Add a special marker for searched location
  Future<void> _addSearchedLocationMarker() async {
    if (pointAnnotationManager == null || 
        searchedLatitude == null || 
        searchedLongitude == null) {
      return;
    }

    try {
      // Remove previous searched location marker if exists
      if (searchedLocationMarker != null) {
        await pointAnnotationManager!.delete(searchedLocationMarker!);
      }

      // Create a distinctive marker for searched location
      searchedLocationMarker = await pointAnnotationManager!.create(
        mapbox.PointAnnotationOptions(
          geometry: mapbox.Point(
            coordinates: mapbox.Position.fromJson(
                [searchedLongitude!, searchedLatitude!]),
          ),
          iconImage: "custom-marker",
          iconSize: 1.5, // Larger size to distinguish from spot markers
          textField: searchedLocationName ?? "📍 Searched Location",
          textSize: 14,
          textOffset: [0, 2.5],
          textColor: Colors.red.toARGB32(), // Red color to stand out
          iconColor: Colors.red.toARGB32(),
        ),
      );

      appLog('DEBUG: Added searched location marker at ($searchedLatitude, $searchedLongitude)');
    } catch (e) {
      appLog('ERROR: Failed to add searched location marker: $e');
    }
  }

  void onPointAnnotationTap(mapbox.PointAnnotation annotation) {
    final spot = markerSpotMap[annotation.id];
    if (spot != null) {
      appLog('DEBUG: Marker tapped: ${spot.title}');

      // Navigate to spot details screen
      Get.toNamed(
        AppRoutes.spotDetailsScreen,
        arguments: {
          'spotId': spot.id,
          'title': spot.title,
          'latitude': spot.latitude,
          'longitude': spot.longitude,
          'description': spot.description,
          'address': spot.address,
        },
      );

      Fluttertoast.showToast(
        msg: "Opening ${spot.title}",
        backgroundColor: Colors.green,
        textColor: Colors.white,
      );
    } else {
      appLog('DEBUG: No spot data found for marker: ${annotation.id}');
      Fluttertoast.showToast(
        msg: "Spot information not available",
        backgroundColor: Colors.orange,
        textColor: Colors.white,
      );
    }
  }

  /// Refresh location with smooth animation (back to GPS location)
  Future<void> refreshLocation() async {
    await getUserLocation();
    if (currentPosition != null) {
      // Clear searched location to go back to GPS location
      searchedLatitude = null;
      searchedLongitude = null;
      searchedLocationName = null;
      
      // Remove searched location marker
      if (searchedLocationMarker != null && pointAnnotationManager != null) {
        try {
          await pointAnnotationManager!.delete(searchedLocationMarker!);
          searchedLocationMarker = null;
        } catch (e) {
          appLog('ERROR: Failed to remove searched location marker: $e');
        }
      }
      
      // Use flyTo for smooth animation
      await mapboxMap.flyTo(
        mapbox.CameraOptions(
          center: mapbox.Point(
            coordinates: mapbox.Position.fromJson([
              currentPosition!.longitude,
              currentPosition!.latitude,
            ]),
          ),
          zoom: 15.0,
        ),
        mapbox.MapAnimationOptions(
          duration: 2000, // 2 seconds animation
          startDelay: 0,
        ),
      );

      // Refresh nearby spots after updating location
      await fetchNearbySpots();
      
      Fluttertoast.showToast(
        msg: "Returned to your current location",
        backgroundColor: Colors.blue,
        textColor: Colors.white,
      );
    }
  }

  /// Update map style based on selection
  Future<void> updateMapStyle(String mapType) async {
    String styleUri;
    switch (mapType) {
      case 'Satellite':
        styleUri = satelliteStyleUri;
        break;
      case 'Terrain':
        styleUri = terrainStyleUri;
        break;
      case 'OutDoor':
      default:
        styleUri = defaultStyleUri;
        break;
    }

    try {
      await mapboxMap.loadStyleURI(styleUri);
      selectedMapType = mapType;
      update(); // Update UI
    } catch (e) {
      Fluttertoast.showToast(
        msg: "Failed to change map style: $e",
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
    }
  }

  /// Fetch suggestions as user types
  Future<void> fetchSuggestions(String query) async {
    if (query.isEmpty) {
      searchSuggestions = [];
      isSearching = false;
      update();
      return;
    }

    isSearching = true;
    update();

    try {
      final String url =
          MapboxEndpoints.autocompleteGeocoding(query, mapboxAccessToken);

      final dio = Dio();
      final response = await dio.get(url);

      if (response.statusCode == 200) {
        searchSuggestions = response.data['features'];
      }
    } catch (e) {
      appLog('Suggestion Error: $e');
    } finally {
      isSearching = false;
      update();
    }
  }

  /// Search for a location and move camera
  Future<void> searchLocation(String query) async {
    if (query.isEmpty) return;

    // Clear suggestions when a search is executed
    searchSuggestions = [];
    update();

    try {
      final String url =
          MapboxEndpoints.forwardGeocoding(query, mapboxAccessToken);

      final dio = Dio();
      final response = await dio.get(url);

      if (response.statusCode == 200 && response.data['features'].isNotEmpty) {
        final feature = response.data['features'][0];
        final List<dynamic> center = feature['center']; // [longitude, latitude]

        // Store the searched location coordinates and name
        // Ensure proper type conversion and precision
        searchedLongitude = (center[0] as num).toDouble();
        searchedLatitude = (center[1] as num).toDouble();
        searchedLocationName = feature['place_name'] ?? query;
        
        appLog('=== SEARCH LOCATION ===', type: LogType.info);
        appLog('Query: $query', type: LogType.info);
        appLog('Searched Latitude: $searchedLatitude', type: LogType.info);
        appLog('Searched Longitude: $searchedLongitude', type: LogType.info);
        appLog('Location Name: $searchedLocationName', type: LogType.info);

        // Move camera to searched location
        await mapboxMap.flyTo(
          mapbox.CameraOptions(
            center: mapbox.Point(
              coordinates: mapbox.Position.fromJson(
                  [searchedLongitude!, searchedLatitude!]),
            ),
            zoom: 14.0,
          ),
          mapbox.MapAnimationOptions(duration: 2000),
        );

        // Add marker for searched location
        await _addSearchedLocationMarker();

        // Fetch nearby spots for the searched location
        await fetchNearbySpots();
        
        Fluttertoast.showToast(
          msg: "Showing spots near $query",
          backgroundColor: Colors.green,
          textColor: Colors.white,
        );
      } else {
        Fluttertoast.showToast(msg: "Location not found");
      }
    } catch (e) {
      appLog('Search Error: $e', type: LogType.error);
      Fluttertoast.showToast(msg: "Error searching location");
    }
  }

  @override
  void onClose() {
    searchController.dispose();
    super.onClose();
  }

  // Offline map methods
  Future<void> checkOfflineMapAvailability() async {
    try {
      isOfflineMapAvailable =
          await _offlineMapService.hasRegion(regionId: offlineRegionId);
      update();

      if (isOfflineMapAvailable) {
        appLog('Offline map available: $offlineRegionId',
            type: LogType.info, source: 'OFFLINE_MAP');
      }
    } catch (e) {
      appLog('Error checking offline map: $e',
          type: LogType.error, source: 'OFFLINE_MAP');
      isOfflineMapAvailable = false;
      update();
    }
  }

  Future<void> downloadOfflineMap() async {
    if (currentPosition == null) {
      Fluttertoast.showToast(msg: "Location not available");
      return;
    }

    isDownloading = true;
    downloadProgress = 0.0;
    update();

    try {
      // Define Dhaka region bounds (rough estimate)
      final bounds = mapbox.CoordinateBounds(
        southwest: mapbox.Point(coordinates: mapbox.Position(90.33, 23.67)),
        northeast: mapbox.Point(coordinates: mapbox.Position(90.50, 23.90)),
        infiniteBounds: false,
      );

      await _offlineMapService.downloadRegion(
        bounds: bounds,
        minZoom: 10,
        maxZoom: 16,
        styleUri: defaultStyleUri,
        regionId: offlineRegionId,
        onProgress: (progress) {
          downloadProgress = progress;
          update();
        },
      );

      // Note: downloadRegion currently starts the download and logs,
      // in a real scenario we'd await completion if it returned a future that completes when done.
      // But based on the service code, it uses loadTileRegion which is async.

      // We will check periodically if it's finished or just let the progress listener handle it.
      // For now, let's assume it's started successfully.
      Fluttertoast.showToast(msg: "Download started...");
    } catch (e) {
      appLog('Error starting download: $e',
          type: LogType.error, source: 'OFFLINE_MAP');
      isDownloading = false;
      update();
    }
  }

  Future<void> toggleOfflineMode() async {
    if (!isOfflineMapAvailable) {
      Fluttertoast.showToast(
          msg: "No offline map available. Please download first.");
      return;
    }

    useOfflineMap = !useOfflineMap;

    if (useOfflineMap) {
      try {
        // Use a style that has been downloaded
        await mapboxMap.loadStyleURI(defaultStyleUri);
        Fluttertoast.showToast(msg: "Offline mode enabled");
        appLog('Switched to offline mode',
            type: LogType.info, source: 'OFFLINE_MAP');
      } catch (e) {
        appLog('Error switching to offline mode: $e',
            type: LogType.error, source: 'OFFLINE_MAP');
        useOfflineMap = false;
        Fluttertoast.showToast(msg: "Failed to enable offline mode");
      }
    } else {
      try {
        await mapboxMap.loadStyleURI(defaultStyleUri);
        Fluttertoast.showToast(msg: "Online mode enabled");
        appLog('Switched to online mode',
            type: LogType.info, source: 'OFFLINE_MAP');
      } catch (e) {
        appLog('Error switching to online mode: $e',
            type: LogType.error, source: 'OFFLINE_MAP');
        Fluttertoast.showToast(msg: "Failed to enable online mode");
      }
    }
    update();
  }

  @override
  void onInit() {
    mapWidget = mapbox.MapWidget(
      onMapCreated: onMapCreated,
      cameraOptions: mapbox.CameraOptions(),
    );

    markerPoint = mapbox.Point(
        coordinates:
            mapbox.Position.fromJson([23.78105597835364, 90.40762703426819]));

    // Check for offline map on initialization
    checkOfflineMapAvailability();

    super.onInit();
  }
}
