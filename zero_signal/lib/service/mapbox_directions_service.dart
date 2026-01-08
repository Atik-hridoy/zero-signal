import 'package:dio/dio.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:zero_signal/utils/app_log/app_log.dart';

class MapboxDirectionsService {
  static const String _mapboxAccessToken = 'pk.eyJ1IjoibGVkZTE4IiwiYSI6ImNtZzgzcmxodDAyejIybXIzcHUyZGRyMzgifQ.jbe1XMovv8MF5TGitB9PwQ';
  static const String _baseUrl = 'https://api.mapbox.com/directions/v5';
  
  static final Dio _dio = Dio();

  /// Get route from Mapbox Directions API
  static Future<List<mapbox.Position>?> getRoute(
    double startLat, 
    double startLon, 
    double endLat, 
    double endLon, {
    String profile = 'driving',
  }) async {
    try {
      appLog('=== Getting Mapbox route ===', type: LogType.info, source: 'MAPBOX_SERVICE');
      appLog('From: $startLat, $startLon To: $endLat, $endLon', type: LogType.info, source: 'MAPBOX_SERVICE');

      final String url = '$_baseUrl/mapbox/$profile/$startLon,$startLat;$endLon,$endLat'
          '?access_token=$_mapboxAccessToken'
          '&geometries=geojson'
          '&overview=full';

      appLog('Directions API URL: $url', type: LogType.info, source: 'MAPBOX_SERVICE');

      // Set timeout for Dio request
      _dio.options.connectTimeout = const Duration(seconds: 10);
      _dio.options.receiveTimeout = const Duration(seconds: 10);
      
      final response = await _dio.get(url);
      appLog('Response status: ${response.statusCode}', type: LogType.info, source: 'MAPBOX_SERVICE');

      if (response.statusCode == 200) {
        final data = response.data;
        appLog('Decoded data keys: ${data.keys.toList()}', type: LogType.info, source: 'MAPBOX_SERVICE');

        final routes = data['routes'] as List;

        if (routes.isNotEmpty) {
          final geometry = routes[0]['geometry'];
          final coordinates = geometry['coordinates'] as List;

          appLog('Got route with ${coordinates.length} coordinate points', type: LogType.info, source: 'MAPBOX_SERVICE');
          appLog('First 3 coordinates: ${coordinates.take(3).toList()}', type: LogType.info, source: 'MAPBOX_SERVICE');

          // Convert coordinates to Position list
          final routeCoordinates = coordinates.map((coord) {
            return mapbox.Position(coord[0], coord[1]);
          }).toList();

          appLog('Route coordinates converted successfully', type: LogType.info, source: 'MAPBOX_SERVICE');
          return routeCoordinates;
        } else {
          appLog('No routes found in response', type: LogType.warning, source: 'MAPBOX_SERVICE');
        }
      } else {
        appLog('API call failed with status ${response.statusCode}', type: LogType.error, source: 'MAPBOX_SERVICE');
        appLog('Response body: ${response.data}', type: LogType.error, source: 'MAPBOX_SERVICE');
      }
    } catch (e) {
      appLog('Error getting Mapbox route: $e', type: LogType.error, source: 'MAPBOX_SERVICE');
    }
    return null;
  }

  /// Get route with timeout protection (for use in compute isolates)
  static Future<List<mapbox.Position>?> getRouteWithTimeout(
    double startLat, 
    double startLon, 
    double endLat, 
    double endLon, {
    String profile = 'driving',
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      return await getRoute(startLat, startLon, endLat, endLon, profile: profile)
          .timeout(timeout);
    } catch (e) {
      appLog('Timeout or error in getRouteWithTimeout: $e', type: LogType.error, source: 'MAPBOX_SERVICE');
      return null;
    }
  }

  /// Static function for compute to get route coordinates off main thread
  static Future<List<mapbox.Position>?> getRouteCoordinatesCompute(Map<String, dynamic> params) async {
    try {
      final double startLat = params['startLat'];
      final double startLon = params['startLon'];
      final double endLat = params['endLat'];
      final double endLon = params['endLon'];
      final String profile = params['profile'] ?? 'driving';

      return await getRouteWithTimeout(startLat, startLon, endLat, endLon, profile: profile);
    } catch (e) {
      appLog('Error in getRouteCoordinatesCompute: $e', type: LogType.error, source: 'MAPBOX_SERVICE');
      return null;
    }
  }
}
