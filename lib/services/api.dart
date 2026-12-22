/// Talking to the LHMIS server.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config.dart';
import 'photos.dart' show imageTypeOf;

/// No connection, or the server could not be reached.
class OfflineError implements Exception {
  const OfflineError();
  String get message => 'No connection to the LHMIS server. Try again when you are online.';
  @override
  String toString() => message;
}

/// The server answered with an error.
class ServerError implements Exception {
  const ServerError(this.message, this.status);
  final String message;
  final int status;
  @override
  String toString() => message;
}

/// The person signed in on the app.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.role,
    this.mustChangePassword = false,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String? ?? '',
    email: json['email'] as String,
    firstName: json['first_name'] as String,
    lastName: json['last_name'] as String,
    role: json['role'] as String,
    mustChangePassword: json['must_change_password'] == true,
  );

  final String id;
  final String email;
  final String firstName;
  final String lastName;
  final String role;

  /// A temporary password (new account, or reset by an administrator): the
  /// person must choose their own before doing anything else.
  final bool mustChangePassword;

  AppUser withPasswordChanged() => AppUser(
    id: id,
    email: email,
    firstName: firstName,
    lastName: lastName,
    role: role,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'first_name': firstName,
    'last_name': lastName,
    'role': role,
    'must_change_password': mustChangePassword,
  };
}

class ApiResponse {
  const ApiResponse(this.status, this.body);
  final int status;
  final Object? body;

  bool get ok => status >= 200 && status < 300;
  Map<String, dynamic> get json => body as Map<String, dynamic>;

  /// The message the server gave for an error, or a fallback.
  String message(String fallback) {
    final detail = body is Map ? (body as Map)['detail'] : null;
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty && detail.first is Map && detail.first['msg'] is String) {
      return detail.first['msg'] as String;
    }
    return fallback;
  }
}

class Api {
  Api({http.Client? client, String baseUrl = apiUrl})
    : _client = client ?? http.Client(),
      _base = baseUrl.replaceAll(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _base;
  static const _timeout = Duration(seconds: 30);

  Uri url(String path) => Uri.parse('$_base/api/v1$path');

  Map<String, String> _headers(String? token) => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<ApiResponse> _send(Future<http.Response> Function() request) async {
    try {
      final response = await request().timeout(_timeout);
      final text = utf8.decode(response.bodyBytes);
      Object? body;
      try {
        body = text.isEmpty ? null : jsonDecode(text);
      } on FormatException {
        body = null;
      }
      return ApiResponse(response.statusCode, body);
    } on SocketException {
      throw const OfflineError();
    } on TimeoutException {
      throw const OfflineError();
    } on http.ClientException {
      throw const OfflineError();
    } on HandshakeException {
      throw const OfflineError();
    }
  }

  Future<ApiResponse> get(String path, {String? token}) =>
      _send(() => _client.get(url(path), headers: _headers(token)));

  Future<ApiResponse> post(String path, Object? body, {String? token}) =>
      _send(() => _client.post(url(path), headers: _headers(token), body: jsonEncode(body)));

  Future<ApiResponse> patch(String path, Object? body, {String? token}) =>
      _send(() => _client.patch(url(path), headers: _headers(token), body: jsonEncode(body)));

  /// Send a file as multipart form data, in the field "file".
  Future<ApiResponse> upload(String path, File file, {required String token}) => _send(() async {
    final bytes = await file.readAsBytes();
    final request = http.MultipartRequest('POST', url(path))
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Accept'] = 'application/json'
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: file.uri.pathSegments.last,
          contentType: MediaType.parse(imageTypeOf(bytes) ?? 'image/jpeg'),
        ),
      );
    return http.Response.fromStream(await _client.send(request));
  });
}
