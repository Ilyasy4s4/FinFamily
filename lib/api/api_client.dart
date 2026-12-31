import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kesalahan yang berasal dari backend atau koneksi.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Klien HTTP tunggal untuk backend NestJS FinFamily.
///
/// Semua response sukses berbentuk amplop
/// `{success, message, statusCode, data}` sehingga method di sini
/// mengembalikan bagian `data` saja.
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  static const _tokenKey = 'finfamily_access_token';

  /// Mode fixture dipakai oleh unit/widget test lama yang memanggil `reset()`.
  /// Aplikasi sebenarnya selalu berjalan dengan [fixtureMode] = false.
  bool fixtureMode = false;

  late String baseUrl = defaultBaseUrl();

  http.Client _http = http.Client();
  String? _token;
  bool _handlingUnauthorized = false;

  /// Dipanggil ketika request terautentikasi mendapat 401.
  Future<void> Function()? onUnauthorized;

  bool get isRemote => !fixtureMode;
  String? get token => _token;

  static String defaultBaseUrl() {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) {
      return fromEnv.replaceAll(RegExp(r'/+$'), '');
    }
    if (kIsWeb) return 'http://localhost:3000/api/v1';
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Emulator Android memetakan localhost host ke 10.0.2.2.
      return 'http://10.0.2.2:3000/api/v1';
    }
    return 'http://localhost:3000/api/v1';
  }

  /// Konfigurasi untuk test atau override alamat backend.
  void configure({
    http.Client? client,
    String? baseUrlOverride,
    bool? fixtureModeOverride,
  }) {
    if (client != null) _http = client;
    if (baseUrlOverride != null) {
      baseUrl = baseUrlOverride.replaceAll(RegExp(r'/+$'), '');
    }
    if (fixtureModeOverride != null) fixtureMode = fixtureModeOverride;
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString(_tokenKey);
    } catch (_) {
      // Penyimpanan lokal tidak tersedia (mis. test): token tetap di memori.
    }
  }

  Future<void> setToken(String? token, {bool persist = true}) async {
    _token = token;
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (token == null) {
        await prefs.remove(_tokenKey);
      } else {
        await prefs.setString(_tokenKey, token);
      }
    } catch (_) {
      // Abaikan kegagalan penyimpanan; sesi tetap jalan di memori.
    }
  }

  void setTokenSync(String? token) {
    _token = token;
  }

  Map<String, String> _headers({required bool auth, bool json = true}) => {
    if (json) 'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (auth && _token != null) 'Authorization': 'Bearer $_token',
  };

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final base = Uri.parse('$baseUrl$normalizedPath');
    if (query == null || query.isEmpty) return base;
    final clean = <String, String>{};
    query.forEach((key, value) {
      if (value == null) return;
      final text = value.toString();
      if (text.isEmpty) return;
      clean[key] = text;
    });
    if (clean.isEmpty) return base;
    return base.replace(queryParameters: {...base.queryParameters, ...clean});
  }

  dynamic _decodeBody(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return body;
    }
  }

  String _errorMessage(dynamic decoded, int statusCode) {
    if (decoded is Map) {
      final message = decoded['message'];
      if (message is List) {
        final parts = message
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList();
        if (parts.isNotEmpty) return parts.join('\n');
      }
      if (message is String && message.trim().isNotEmpty) {
        return message;
      }
      final error = decoded['error'];
      if (error is String && error.trim().isNotEmpty) return error;
    }
    if (decoded is String && decoded.trim().isNotEmpty && !decoded.startsWith('<')) {
      return decoded;
    }
    return 'Terjadi kesalahan pada server (HTTP $statusCode).';
  }

  Future<void> _handleUnauthorized() async {
    if (_handlingUnauthorized) return;
    _handlingUnauthorized = true;
    await setToken(null);
    try {
      await onUnauthorized?.call();
    } finally {
      _handlingUnauthorized = false;
    }
  }

  Future<dynamic> _handleResponse(
    http.Response response, {
    required bool auth,
    bool sessionGuard = true,
  }) async {
    final decoded = _decodeBody(response.body);
    final status = response.statusCode;

    if (status >= 200 && status < 300) {
      if (decoded is Map<String, dynamic> &&
          decoded.containsKey('data') &&
          decoded['success'] == true) {
        return decoded['data'];
      }
      if (decoded is Map && decoded.containsKey('data') && decoded['success'] == true) {
        return decoded['data'];
      }
      return decoded;
    }

    if (status == 401 && auth && sessionGuard && _token != null) {
      await _handleUnauthorized();
    }
    throw ApiException(_errorMessage(decoded, status), statusCode: status);
  }

  Future<http.Response> _sendGuarded(
    Future<http.Response> Function() send, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    try {
      return await send().timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        'Permintaan ke server terlalu lama. Periksa koneksi lalu coba lagi.',
      );
    } catch (_) {
      throw const ApiException(
        'Tidak dapat terhubung ke server FinFamily. Pastikan backend berjalan dan alamat API benar.',
      );
    }
  }

  /// [sessionGuard] = false menonaktifkan logout otomatis saat respons 401
  /// (mis. endpoint yang memakai 401 untuk "password saat ini salah").
  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    bool auth = true,
    bool sessionGuard = true,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final uri = _uri(path, query);
    final headers = _headers(auth: auth);
    final encoded = body == null ? null : jsonEncode(body);

    final response = await _sendGuarded(() {
      return switch (method) {
        'GET' => _http.get(uri, headers: headers),
        'POST' => _http.post(uri, headers: headers, body: encoded),
        'PUT' => _http.put(uri, headers: headers, body: encoded),
        'PATCH' => _http.patch(uri, headers: headers, body: encoded),
        'DELETE' => _http.delete(uri, headers: headers, body: encoded),
        _ => Future.error(ArgumentError('Method tidak didukung: $method')),
      };
    }, timeout: timeout);
    return _handleResponse(response, auth: auth, sessionGuard: sessionGuard);
  }

  /// Kirim `multipart/form-data` berisi satu file (mis. foto struk) dan field
  /// tambahan. Mengembalikan bagian `data` dari amplop respons seperti [request].
  Future<dynamic> postMultipart(
    String path, {
    required String fileField,
    required List<int> bytes,
    required String filename,
    String? contentType,
    Map<String, String> fields = const {},
    bool auth = true,
  }) async {
    final uri = _uri(path);
    final request = http.MultipartRequest('POST', uri);
    request.headers['Accept'] = 'application/json';
    if (auth && _token != null) {
      request.headers['Authorization'] = 'Bearer $_token';
    }
    request.fields.addAll(fields);
    MediaType? mediaType;
    if (contentType != null && contentType.trim().isNotEmpty) {
      try {
        mediaType = MediaType.parse(contentType.trim());
      } catch (_) {
        mediaType = null;
      }
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        fileField,
        bytes,
        filename: filename,
        contentType: mediaType,
      ),
    );

    final response = await _sendGuarded(
      () async {
        final streamed = await _http.send(request);
        return http.Response.fromStream(streamed);
      },
      timeout: const Duration(seconds: 60),
    );
    return _handleResponse(response, auth: auth);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query, bool auth = true}) =>
      request('GET', path, query: query, auth: auth);

  Future<dynamic> post(
    String path, {
    Object? body,
    bool auth = true,
    bool sessionGuard = true,
  }) => request(
    'POST',
    path,
    body: body,
    auth: auth,
    sessionGuard: sessionGuard,
  );

  Future<dynamic> put(String path, {Object? body, bool auth = true}) =>
      request('PUT', path, body: body, auth: auth);

  Future<dynamic> patch(String path, {Object? body, bool auth = true}) =>
      request('PATCH', path, body: body, auth: auth);

  Future<dynamic> delete(String path, {Object? body, bool auth = true}) =>
      request('DELETE', path, body: body, auth: auth);
}
