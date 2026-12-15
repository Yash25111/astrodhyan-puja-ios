import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../storage/local_storage.dart';
import 'api_endpoints.dart';
import 'api_exception.dart';

class HttpService {
  HttpService({
    required this.storage,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
    this.onForbidden,
  }) : _client = client ?? http.Client();

  final LocalStorage storage;
  final http.Client _client;
  final Duration timeout;

  /// Called when an authenticated request returns 403.
  /// Set it after AuthBloc is created.
  VoidCallback? onForbidden;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final base = path.startsWith('http')
        ? Uri.parse(path)
        : Uri.parse('${ApiEndpoints.baseUrl}$path');
    if (query == null || query.isEmpty) return base;
    return base.replace(
      queryParameters: {
        ...base.queryParameters,
        for (final entry in query.entries)
          if (entry.value != null) entry.key: '${entry.value}',
      },
    );
  }

  Future<Map<String, String>> _headers({
    bool auth = true,
    String? language,
    bool json = true,
  }) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (json) headers['Content-Type'] = 'application/json';
    if (language != null && language.isNotEmpty) {
      headers['Accept-Language'] = language;
    }
    if (auth) {
      final token = await storage.getString(LocalStorage.accessToken);
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<dynamic> get(
      String path, {
        Map<String, dynamic>? query,
        bool auth = true,
        String? language,
      }) async {
    return _request(
      auth: auth,
          () async => _client.get(
        _uri(path, query),
        headers: await _headers(auth: auth, language: language, json: false),
      ),
    );
  }

  Future<dynamic> post(
      String path, {
        Map<String, dynamic>? body,
        bool auth = true,
        String? language,
      }) {
    return _request(
      auth: auth,
          () async => _client.post(
        _uri(path),
        headers: await _headers(auth: auth, language: language),
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
    );
  }

  Future<dynamic> put(
      String path, {
        Map<String, dynamic>? body,
        bool auth = true,
        String? language,
      }) {
    return _request(
      auth: auth,
          () async => _client.put(
        _uri(path),
        headers: await _headers(auth: auth, language: language),
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
    );
  }

  /// Semantic alias for PUT, useful when repository methods are named `update*`.
  Future<dynamic> update(
      String path, {
        Map<String, dynamic>? body,
        bool auth = true,
        String? language,
      }) {
    return put(path, body: body, auth: auth, language: language);
  }

  Future<dynamic> patch(
      String path, {
        Map<String, dynamic>? body,
        bool auth = true,
        String? language,
      }) {
    return _request(
      auth: auth,
          () async => _client.patch(
        _uri(path),
        headers: await _headers(auth: auth, language: language),
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
    );
  }

  Future<dynamic> delete(
      String path, {
        Map<String, dynamic>? body,
        bool auth = true,
      }) {
    return _request(
      auth: auth,
          () async => _client.delete(
        _uri(path),
        headers: await _headers(auth: auth),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<dynamic> putMultipart(
      String path, {
        required Map<String, String> fields,
        String? filePath,
        String fileField = 'profile_img',
        bool auth = true,
      }) => _multipart(
    'PUT',
    path,
    fields: fields,
    filePath: filePath,
    fileField: fileField,
    auth: auth,
  );

  Future<dynamic> postMultipart(
      String path, {
        required Map<String, String> fields,
        required String filePath,
        required String fileField,
        bool auth = true,
      }) => _multipart(
    'POST',
    path,
    fields: fields,
    filePath: filePath,
    fileField: fileField,
    auth: auth,
  );

  Future<dynamic> _multipart(
      String method,
      String path, {
        required Map<String, String> fields,
        required String? filePath,
        required String fileField,
        required bool auth,
      }) async {
    final request = http.MultipartRequest(method, _uri(path));
    request.headers.addAll(await _headers(auth: auth, json: false));
    request.fields.addAll(fields);
    if (filePath != null && filePath.trim().isNotEmpty) {
      final file = File(filePath);
      if (!await file.exists()) {
        throw const ApiException('Selected image file was not found.');
      }
      request.files.add(await http.MultipartFile.fromPath(fileField, filePath));
    }
    try {
      final streamed = await request.send().timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      await _captureToken(response);
      return _decode(response, auth: auth);
    } on TimeoutException catch (e) {
      throw ApiException('Request timed out. Please try again.', cause: e);
    } on SocketException catch (e) {
      throw ApiException('No internet connection.', cause: e);
    }
  }

  Future<dynamic> _request(
      Future<http.Response> Function() request, {
        required bool auth,
      }) async {
    try {
      final response = await request().timeout(timeout);
      await _captureToken(response);
      return _decode(response, auth: auth);
    } on TimeoutException catch (e) {
      throw ApiException('Request timed out. Please try again.', cause: e);
    } on SocketException catch (e) {
      throw ApiException('No internet connection.', cause: e);
    } on http.ClientException catch (e) {
      throw ApiException('Unable to connect to the server.', cause: e);
    }
  }

  Future<void> _captureToken(http.Response response) async {
    final refreshed =
        response.headers['x-refreshed-token'] ??
            response.headers['x-access-token'] ??
            response.headers['access-token'];
    if (refreshed != null && refreshed.isNotEmpty) {
      await storage.setString(LocalStorage.accessToken, refreshed);
    }
    final authorization = response.headers['authorization'];
    if (authorization != null && authorization.startsWith('Bearer ')) {
      await storage.setString(
        LocalStorage.accessToken,
        authorization.substring('Bearer '.length),
      );
    }
  }

  dynamic _decode(http.Response response, {required bool auth}) {
    final rawBody = response.body;
    _logApiResponse(response, rawBody);
    dynamic body;
    try {
      body = rawBody.trim().isEmpty ? <String, dynamic>{} : jsonDecode(rawBody);
    } catch (_) {
      body = rawBody;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // 403 on an authenticated request: session is no longer valid.
      if (response.statusCode == 403 && auth) onForbidden?.call();
      final message = body is Map && body['message'] != null
          ? '${body['message']}'
          : response.reasonPhrase ?? 'Request failed';
      throw ApiException(message, statusCode: response.statusCode);
    }
    if (body is Map && body['success'] == false) {
      throw ApiException(
        '${body['message'] ?? 'Request failed'}',
        statusCode: response.statusCode,
      );
    }
    return body;
  }

  void _logApiResponse(http.Response response, String body) {
    if (!kDebugMode) return;
    debugPrint('API URL: ${response.request?.url ?? 'unknown'}');
    debugPrint('API Status: ${response.statusCode}');

    // Keep long response bodies below the per-line device log limit.
    const chunkSize = 800;
    var start = 0;
    do {
      var end = math.min(start + chunkSize, body.length);
      if (end < body.length) {
        final next = body.codeUnitAt(end);
        // Keep both halves of a Unicode surrogate pair in the same chunk.
        if (next >= 0xDC00 && next <= 0xDFFF) end--;
      }
      final label = start == 0 ? 'API Response' : 'API Response (continued)';
      debugPrint('$label: ${body.substring(start, end)}');
      start = end;
    } while (start < body.length);
  }

  void dispose() => _client.close();
}