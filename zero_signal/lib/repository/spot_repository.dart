import 'dart:convert';
import 'dart:io';

import '../constant/api_end_point.dart';
import '../screen/share_spot_screen/model/category_response_model.dart';
import '../service/api_service/api_services.dart';
import '../utils/app_log/app_log.dart';
import '../widget/app_snack_bar/app_snack_bar.dart';

// Spot model for coordinates API response
class SpotCoordinateModel {
  final String id;
  final String title;
  final String description;
  final String address;
  final double latitude;
  final double longitude;
  final String type;
  final List<String> images;
  final String user;
  final DateTime createdAt;
  final DateTime updatedAt;

  SpotCoordinateModel({
    required this.id,
    required this.title,
    required this.description,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.type,
    required this.images,
    required this.user,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SpotCoordinateModel.fromJson(Map<String, dynamic> json) {
    return SpotCoordinateModel(
      id: json['_id']?.toString() ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      address: json['address'] ?? '',
      latitude: (json['lat'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['lng'] as num?)?.toDouble() ?? 0.0,
      type: json['type'] ?? '',
      images:
          (json['images'] as List?)?.map((e) => e.toString()).toList() ?? [],
      user: json['user']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] ?? '') ?? DateTime.now(),
    );
  }
}

class CommentModel {
  final String id;
  final String comment;
  final String userName;
  final String userImage;
  final DateTime createdAt;

  CommentModel({
    required this.id,
    required this.comment,
    required this.userName,
    required this.userImage,
    required this.createdAt,
  });

  factory CommentModel.fromJson(Map<String, dynamic> json) {
    String name = 'Unknown User';
    String image = '';

    if (json['user'] is Map) {
      name = json['user']['name'] ?? 'Unknown User';
      image = json['user']['image'] ?? '';
    }

    return CommentModel(
      id: json['_id']?.toString() ?? '',
      comment: json['comment'] ?? '',
      userName: name,
      userImage: image,
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
    );
  }
}

/// Spot Repository: Handles spot-related API calls
class SpotRepository {
  bool _inProgress = false;
  bool get inProgress => _inProgress;

  String _errorMessage = '';
  String get errorMessage => _errorMessage;

  String _successMessage = '';
  String get successMessage => _successMessage;

  /// Fetch all categories with subcategories
  /// Endpoint: GET /category?withSub=true
  Future<CategoryResponse?> fetchCategories() async {
    _inProgress = true;
    _errorMessage = '';
    _successMessage = '';

    try {
      final response = await ApiService.getApi(
        AppApiEndPoint.categoryEndPoint,
      );

      _inProgress = false;

      if (response.statusCode == 200) {
        _successMessage = response.message.isNotEmpty
            ? response.message
            : "Categories retrieved successfully";

        final CategoryResponse categoryResponse =
            CategoryResponse.fromJson(Map<String, dynamic>.from(response.body));

        appLog(
            'Categories fetched successfully: ${categoryResponse.data.length} categories');
        return categoryResponse;
      } else {
        _errorMessage = response.message.isNotEmpty
            ? response.message
            : "Failed to fetch categories";
        appLog(
            'Fetch categories failed - Status: ${response.statusCode}, Message: ${response.message}');
        return null;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred";
      appLog('Fetch categories API Error: $e');
      return null;
    }
  }

  /// Create a new spot
  /// Endpoint: POST /spot with multipart form data
  Future<bool> createSpot({
    required String title,
    required String description,
    required String address,
    required String type, // subcategory ID
    required List<File> images,
  }) async {
    _inProgress = true;
    _errorMessage = '';
    _successMessage = '';

    try {
      // Prepare form data (matching API format: title, type, description, address)
      Map<String, dynamic> body = {
        'title': title,
        'type': type,
        'description': description,
        'address': address,
      };

      // Prepare multipart files - API expects 'image' key (singular)
      List<MultipartBody> multipartFiles =
          images.map((file) => MultipartBody('image', file)).toList();

      final response = await ApiService.postMultipartApi(
        AppApiEndPoint.spotEndPoint,
        body,
        multipartBody: multipartFiles,
      );

      _inProgress = false;

      if (response.statusCode == 200 || response.statusCode == 201) {
        _successMessage = response.message.isNotEmpty
            ? response.message
            : "Spot created successfully";
        appLog('Spot created successfully');
        AppSnackBar.success(_successMessage);
        return true;
      } else {
        _errorMessage = response.message.isNotEmpty
            ? response.message
            : "Failed to create spot";
        appLog(
            'Create spot failed - Status: ${response.statusCode}, Message: ${response.message}');
        AppSnackBar.error(_errorMessage);
        return false;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred";
      appLog('Create spot API Error: $e');
      AppSnackBar.error(_errorMessage);
      return false;
    }
  }

  /// Fetch spots by coordinates
  /// Endpoint: GET /spot/coordinates?lng={longitude}&radius={radius}&lat={latitude}
  /// Note: radius parameter should be in the same unit as API expects (typically meters or km)
  Future<List<SpotCoordinateModel>?> fetchSpotsByCoordinates({
    required double latitude,
    required double longitude,
    required double radius, // radius in km (will be converted if needed)
  }) async {
    _inProgress = true;
    _errorMessage = '';
    _successMessage = '';

    try {
      // Build query parameters
      // Note: Ensure radius is sent as a number, not string for proper API parsing
      final Map<String, dynamic> queryParams = {
        'lat': latitude,
        'lng': longitude,
        'radius': radius,
      };

      appLog('=== SPOT COORDINATES API REQUEST ===', type: LogType.info);
      appLog('Endpoint: ${AppApiEndPoint.spotCoordinatesEndPoint}', type: LogType.info);
      appLog('Latitude: $latitude', type: LogType.info);
      appLog('Longitude: $longitude', type: LogType.info);
      appLog('Radius: $radius km', type: LogType.info);
      appLog('Full URL: ${AppApiEndPoint.spotCoordinatesEndPoint}?lat=$latitude&lng=$longitude&radius=$radius', type: LogType.info);

      final response = await ApiService.getApi(
        AppApiEndPoint.spotCoordinatesEndPoint,
        queryParams: queryParams,
      );

      _inProgress = false;

      appLog('=== SPOT COORDINATES API RESPONSE ===', type: LogType.info);
      appLog('Status Code: ${response.statusCode}', type: LogType.info);
      appLog('Response Body Type: ${response.body.runtimeType}', type: LogType.info);
      
      // Log response body safely
      try {
        if (response.body is Map) {
          appLog('Response Keys: ${(response.body as Map).keys.toList()}', type: LogType.info);
        } else if (response.body is List) {
          appLog('Response is List with ${(response.body as List).length} items', type: LogType.info);
        }
        appLog('Response Body: ${response.body}', type: LogType.info);
      } catch (e) {
        appLog('Could not log response body: $e', type: LogType.warning);
      }

      if (response.statusCode == 200) {
        _successMessage = response.message.isNotEmpty
            ? response.message
            : "Spots retrieved successfully";

        // Parse the response data
        List<dynamic> data = [];

        if (response.body is List) {
          data = response.body as List<dynamic>;
          appLog('✅ Response is a List with ${data.length} items', type: LogType.info);
        } else if (response.body is Map) {
          final Map<String, dynamic> bodyMap = response.body as Map<String, dynamic>;
          
          if (bodyMap.containsKey('data') && bodyMap['data'] != null) {
            final dynamic dataField = bodyMap['data'];
            if (dataField is List) {
              data = dataField;
              appLog('✅ Response is a Map with data field containing ${data.length} items', type: LogType.info);
            } else {
              appLog('⚠️ Response data field is not a List, it is: ${dataField.runtimeType}', type: LogType.warning);
            }
          } else {
            appLog('⚠️ Response Map has no data field. Available keys: ${bodyMap.keys.toList()}', type: LogType.warning);
          }
        } else {
          appLog('⚠️ Unexpected response body type: ${response.body.runtimeType}', type: LogType.warning);
        }

        appLog('📊 Total items to parse: ${data.length}', type: LogType.info);

        final List<SpotCoordinateModel> spots = data
            .map((spotJson) {
              try {
                return SpotCoordinateModel.fromJson(spotJson);
              } catch (e) {
                appLog('⚠️ Error parsing spot: $e', type: LogType.warning);
                rethrow;
              }
            })
            .toList();

        appLog('✅ Successfully parsed ${spots.length} spots', type: LogType.info);
        return spots;
      } else {
        _errorMessage = response.message.isNotEmpty
            ? response.message
            : "Failed to fetch spots (Status: ${response.statusCode})";
        appLog('❌ API returned status ${response.statusCode}: $_errorMessage', type: LogType.error);
        return null;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred: $e";
      appLog('❌ Exception in fetchSpotsByCoordinates: $e', type: LogType.error);
      return null;
    }
  }

  /// Fetch spot details by ID
  /// Endpoint: GET /spot/:id
  Future<SpotCoordinateModel?> fetchSpotDetails(String id) async {
    _inProgress = true;
    _errorMessage = '';
    _successMessage = '';

    try {
      final url = AppApiEndPoint.instance.mySpotDetailEndPoint(id);

      appLog('📡 API Request - Spot Details:');
      appLog('   Endpoint: $url');

      final response = await ApiService.getApi(url);

      _inProgress = false;

      appLog('📡 API Response - Spot Details:');
      appLog('   Status: ${response.statusCode}');

      try {
        // ignore: unnecessary_type_check
        if (response.body is Map || response.body is List) {
          JsonEncoder encoder = const JsonEncoder.withIndent('  ');
          String prettyPrint = encoder.convert(response.body);
          appLog('   Body: \n$prettyPrint');
        } else {
          appLog('   Body: ${response.body}');
        }
      } catch (e) {
        appLog('   Body: ${response.body}');
      }

      if (response.statusCode == 200) {
        _successMessage = response.message.isNotEmpty
            ? response.message
            : "Spot details retrieved successfully";

        // Check if data is nested in 'data' key
        dynamic spotJson = response.body;
        if (response.body.containsKey('data')) {
          spotJson = response.body['data'];
        }

        final spotData = SpotCoordinateModel.fromJson(spotJson);

        appLog('✅ Spot details fetched successfully: ${spotData.title}');
        return spotData;
      } else {
        _errorMessage = response.message.isNotEmpty
            ? response.message
            : "Failed to fetch spot details";
        return null;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred";
      appLog('❌ Fetch spot details API Error: $e');
      return null;
    }
  }

  /// Fetch comments for a spot
  /// Endpoint: GET /comment?spot=:id
  Future<List<CommentModel>?> fetchComments(String spotId) async {
    _inProgress = true;
    _errorMessage = '';

    try {
      final Map<String, dynamic> queryParams = {
        'spot': spotId,
      };

      appLog('📡 API Request - Fetch Comments:');
      appLog('   Endpoint: ${AppApiEndPoint.commentEndPoint}');
      appLog('   Params: $queryParams');

      final response = await ApiService.getApi(
        AppApiEndPoint.commentEndPoint,
        queryParams: queryParams,
      );

      _inProgress = false;

      appLog('📡 API Response - Fetch Comments:');
      appLog('   Status: ${response.statusCode}');
      try {
        // ignore: unnecessary_type_check
        if (response.body is Map || response.body is List) {
          JsonEncoder encoder = const JsonEncoder.withIndent('  ');
          String prettyPrint = encoder.convert(response.body);
          appLog('   Body: \n$prettyPrint');
        } else {
          appLog('   Body: ${response.body}');
        }
      } catch (e) {
        appLog('   Body: ${response.body}');
      }

      if (response.statusCode == 200) {
        List<dynamic> data = [];

        if (response.body['data'] is List) {
          data = response.body['data'];
        } else if (response.body is List) {
          data = response.body as List<dynamic>;
        }

        final List<CommentModel> comments =
            data.map((json) => CommentModel.fromJson(json)).toList();

        appLog('✅ Comments fetched successfully: ${comments.length}');
        return comments;
      } else {
        _errorMessage = response.message;
        appLog('❌ Fetch comments failed: $_errorMessage');
        return null;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred: $e";
      appLog('❌ Fetch comments API Error: $e');
      return null;
    }
  }

  /// Create a new comment
  /// Endpoint: POST /comment
  Future<bool> createComment({
    required String comment,
    required String spotId,
    String type = 'Spot',
  }) async {
    _inProgress = true;
    _errorMessage = '';

    try {
      final Map<String, dynamic> body = {
        'comment': comment,
        'spot': spotId,
        'type': type,
      };

      appLog('📡 API Request - Create Comment:');
      appLog('   Endpoint: ${AppApiEndPoint.commentEndPoint}');
      appLog('   Body: $body');

      final response = await ApiService.postApi(
        AppApiEndPoint.commentEndPoint,
        body,
      );

      _inProgress = false;

      appLog('📡 API Response - Create Comment:');
      appLog('   Status: ${response.statusCode}');
      appLog('   Body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        _successMessage = response.message.isNotEmpty
            ? response.message
            : "Comment posted successfully";
        appLog('✅ Comment created successfully');
        return true;
      } else {
        _errorMessage = response.message.isNotEmpty
            ? response.message
            : "Failed to post comment";
        appLog('❌ Create comment failed: $_errorMessage');
        AppSnackBar.error(_errorMessage);
        return false;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred";
      appLog('❌ Create comment API Error: $e');
      AppSnackBar.error(_errorMessage);
      return false;
    }
  }

  /// Assist at a spot on a specific date
  /// Endpoint: POST /spot/assist/:id
  Future<int?> assistSpot({
    required String spotId,
    required String date,
  }) async {
    _inProgress = true;
    _errorMessage = '';

    try {
      final url = AppApiEndPoint.instance.spotAssistEndPoint(spotId);
      final Map<String, dynamic> body = {
        'date': date,
      };

      appLog('📡 API Request - Assist Spot:');
      appLog('   Endpoint: $url');
      appLog('   Body: $body');

      final response = await ApiService.postApi(url, body);

      _inProgress = false;

      appLog('📡 API Response - Assist Spot:');
      appLog('   Status: ${response.statusCode}');
      appLog('   Body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        _successMessage = response.message.isNotEmpty
            ? response.message
            : "Assistance marked successfully";

        int visitedPeople = 0;
        if (response.body != null &&
            response.body['data'] != null &&
            response.body['data']['visitedPeople'] != null) {
          visitedPeople =
              int.tryParse(response.body['data']['visitedPeople'].toString()) ??
                  0;
        }

        appLog(
            '✅ Assistance marked successfully. Visited people: $visitedPeople');
        return visitedPeople;
      } else {
        _errorMessage = response.message.isNotEmpty
            ? response.message
            : "Failed to mark assistance";
        appLog('❌ Assist spot failed: $_errorMessage');
        AppSnackBar.error(_errorMessage);
        return null;
      }
    } catch (e) {
      _inProgress = false;
      _errorMessage = "Network error occurred";
      appLog('❌ Assist spot API Error: $e');
      AppSnackBar.error(_errorMessage);
      return null;
    }
  }
}
