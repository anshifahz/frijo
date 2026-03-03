import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;

  static const String baseUrl = 'https://frijo.noviindus.in/api/';
  late final Dio _dio;

  ApiService._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Accept': 'application/json'},
      ),
    );

    // Request/Response Logger for debugging Auth issues
    _dio.interceptors.add(
      LogInterceptor(
        requestHeader: true,
        requestBody: true,
        responseHeader: true,
        responseBody: true,
      ),
    );

    // Authentication Interceptor: Automatically injects token into headers
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
            debugPrint('Auth Interceptor: Added token to ${options.path}');
          } else {
            debugPrint('Auth Interceptor: NO TOKEN FOUND for ${options.path}');
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          if (e.response?.statusCode == 401) {
            debugPrint('Unauthorized access - potential expired token');
          } else if (e.response?.statusCode == 404) {
            debugPrint('404 Not Found: ${e.requestOptions.path}');
          }
          return handler.next(e);
        },
      ),
    );
  }

  // --- Login ---
  Future<Map<String, dynamic>> login(String phone, String countryCode) async {
    try {
      final formData = FormData.fromMap({
        'phone': phone,
        'country_code': countryCode,
      });

      final response = await _dio.post('otp_verified', data: formData);
      debugPrint('Login Response: ${response.data}');

      if (response.statusCode == 200 || response.statusCode == 202) {
        final data = response.data;
        if (data != null && data['status'] == true) {
          // Prioritize 'access ' with space as per requirements, fallback to others
          final token =
              data['access '] ??
              data['access'] ??
              ((data['token'] is Map) ? data['token']['access'] : null);

          if (token != null) {
            final trimmedToken = token.toString().trim();
            await saveToken(trimmedToken);
            return data;
          } else {
            debugPrint('Available keys: ${data.keys}');
            throw Exception('Access token missing in response.');
          }
        } else {
          throw Exception(data?['message'] ?? 'Login failed');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } on DioException catch (e) {
      if (e.response != null && e.response?.data is Map) {
        throw Exception(e.response?.data['message'] ?? 'Login failed');
      }
      throw Exception('Network error: ${e.message}');
    }
  }

  // --- Categories ---
  Future<List<dynamic>> getCategories() async {
    try {
      final response = await _dio.get('category_list');
      if (response.statusCode == 200 || response.statusCode == 202) {
        final data = response.data;
        if (data != null && data['status'] == true) {
          return data['categories'] ?? [];
        }
      }
    } catch (e) {
      debugPrint('GetCategories Error: $e');
    }
    return [];
  }

  // --- Home Feeds ---
  Future<Map<String, dynamic>> getHomeFeeds({
    dynamic categoryId,
    int page = 1,
  }) async {
    try {
      final response = await _dio.get(
        'home',
        queryParameters: {'category': categoryId, 'page': page},
      );
      if (response.statusCode == 200 || response.statusCode == 202) {
        return response.data;
      }
    } on DioException catch (e) {
      throw Exception('Failed to load home feeds: ${e.message}');
    }
    throw Exception('Failed to load home feeds');
  }

  // --- My Feeds ---
  Future<Map<String, dynamic>> getMyFeeds({int page = 1}) async {
    try {
      final response = await _dio.get(
        'my_feed',
        queryParameters: {'page': page},
      );
      if (response.statusCode == 200 || response.statusCode == 202) {
        return response.data;
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw Exception('Session expired (401). Please login again.');
      }
      throw Exception('Failed to load my feeds: ${e.message}');
    }
    throw Exception('Failed to load my feeds');
  }

  // --- Add Feed (POST) ---
  Future<void> addFeed({
    required File video,
    required File image,
    required String desc,
    required List<dynamic> categories,
    required Function(double) onProgress,
  }) async {
    FormData formData = FormData.fromMap({
      'video': await MultipartFile.fromFile(video.path),
      'image': await MultipartFile.fromFile(image.path),
      'desc': desc,
      'category': categories,
    });

    try {
      await _dio.post(
        'my_feed',
        data: formData,
        onSendProgress: (sent, total) {
          if (total > 0) {
            onProgress(sent / total);
          }
        },
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw Exception('Session expired. Please login to upload.');
      }
      throw Exception('Upload failed: ${e.message}');
    }
  }

  // --- Token Management ---
  Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', token);
  }

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    if (token == null || token.trim().isEmpty || token == "null") return null;
    return token.trim();
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
  }
}
