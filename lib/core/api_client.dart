import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_config.dart';

/// Error thrown by every API call. Show [message], branch on [statusCode]/[code].
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.code = 'UNKNOWN',
    this.statusCode,
    this.body,
  });

  final String message;
  final String code;
  final int? statusCode;
  final Map<String, dynamic>? body;

  factory ApiException.fromDio(DioException e) {
    final raw = e.response?.data;
    if (raw is Map) {
      final body = Map<String, dynamic>.from(raw);
      return ApiException(
        message: (body['message'] ?? body['error'] ?? 'Something went wrong, try again')
            .toString(),
        code: 'SERVER_ERROR',
        statusCode: e.response?.statusCode,
        body: body,
      );
    }
    switch (e.type) {
      case DioExceptionType.connectionError:
        return const ApiException(
          message: 'Cannot reach the server. Check your internet and try again.',
          code: 'NETWORK',
        );
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const ApiException(
          message: 'The server is taking too long. It may be waking up, try again in a moment.',
          code: 'TIMEOUT',
        );
      default:
        return ApiException(
          message: 'Something went wrong, try again',
          code: 'SERVER_ERROR',
          statusCode: e.response?.statusCode,
        );
    }
  }

  @override
  String toString() => message;
}

/// Session token in secure storage.
class TokenStore {
  static const _kToken = 'whatsappSessionToken';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String? accessToken;

  Future<void> load() async {
    try {
      accessToken = await _storage.read(key: _kToken);
    } catch (_) {}
  }

  Future<void> save(String token) async {
    accessToken = token;
    try {
      await _storage.write(key: _kToken, value: token);
    } catch (_) {}
  }

  Future<void> clearSession() async {
    accessToken = null;
    try {
      await _storage.delete(key: _kToken);
    } catch (_) {}
  }
}

void _log(String m) {
  if (kDebugMode) debugPrint(m);
}

/// Single Dio instance: base URL, bearer header, 401 -> session expired.
/// The backend has no refresh endpoint, so a 401 ends the session.
class ApiClient {
  ApiClient._() {
    _dio = Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 60), // Render cold start
      receiveTimeout: const Duration(seconds: 90),
      headers: {'Accept': 'application/json'},
    ));

    _dio.interceptors.addAll([
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = tokens.accessToken;
          if (token != null && !_public.contains(options.path)) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (e, handler) async {
          if (e.response?.statusCode == 401 &&
              !_public.contains(e.requestOptions.path) &&
              tokens.accessToken != null) {
            await tokens.clearSession();
            onSessionExpired?.call();
          }
          handler.next(e);
        },
      ),
      // Debug logging only. Never logs headers or bodies (token/passwords).
      InterceptorsWrapper(
        onRequest: (o, h) {
          _log('REQUEST ${o.method} ${o.baseUrl}${o.path} ${o.queryParameters}');
          h.next(o);
        },
        onResponse: (r, h) {
          _log('RESPONSE ${r.statusCode} ${r.requestOptions.path}');
          h.next(r);
        },
        onError: (e, h) {
          _log('ERROR ${e.response?.statusCode} ${e.requestOptions.path} ${e.message}');
          h.next(e);
        },
      ),
    ]);
  }

  static final ApiClient instance = ApiClient._();
  static VoidCallback? onSessionExpired;
  static const _public = {'/api/auth/login'};

  final TokenStore tokens = TokenStore();
  late final Dio _dio;

  Future<void> init() => tokens.load();

  Map<String, dynamic> _body(Response<dynamic> res) {
    final d = res.data;
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  /// JSON request. Returns the decoded body. Throws [ApiException].
  Future<Map<String, dynamic>> send(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(method: method),
      );
      return _body(res);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// multipart/form-data upload (boundary is set by Dio).
  Future<Map<String, dynamic>> upload(String path, FormData form) async {
    try {
      final res = await _dio.post<dynamic>(
        path,
        data: form,
        options: Options(
          sendTimeout: const Duration(minutes: 3),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      return _body(res);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Raw bytes download (CSV export). Throws [ApiException].
  Future<List<int>> download(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'text/csv'},
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      return res.data ?? <int>[];
    } on DioException catch (e) {
      final raw = e.response?.data;
      if (raw is List<int>) {
        Object? decoded;
        try {
          decoded = jsonDecode(utf8.decode(raw));
        } catch (_) {}
        if (decoded is Map) {
          final body = Map<String, dynamic>.from(decoded);
          throw ApiException(
            message: (body['message'] ?? 'Something went wrong, try again').toString(),
            code: 'SERVER_ERROR',
            statusCode: e.response?.statusCode,
            body: body,
          );
        }
      }
      throw ApiException.fromDio(e);
    }
  }
}
