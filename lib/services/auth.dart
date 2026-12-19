/// Signing in on the app.
///
/// Signing in needs a connection. The server returns a short-lived access
/// token (kept in memory) and a renewal token, kept in the phone's protected
/// storage, which gets a new access token when one is needed to sync. The app
/// is used offline between syncs; only syncing needs a live session.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';

/// Why the server ended the session. "deactivated" and "not_allowed" mean the
/// phone's data is removed.
class SignedOutError implements Exception {
  const SignedOutError(this.message, this.reason);
  final String message;
  final String reason;

  bool get removesData => reason == 'deactivated' || reason == 'not_allowed';

  @override
  String toString() => message;
}

class Auth {
  Auth(this._api, [FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final Api _api;
  final FlutterSecureStorage _storage;

  static const _renewalKey = 'lhmis.renewal';
  static const _userKey = 'lhmis.user';
  // Renew a little before the access token runs out.
  static const _early = Duration(minutes: 1);

  String? _accessToken;
  DateTime? _expiresAt;
  Future<String>? _renewing;

  /// The person last signed in on this phone (kept while their session needs renewing).
  Future<AppUser?> savedUser() async {
    final value = await _storage.read(key: _userKey);
    return value == null ? null : AppUser.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  /// Whether the phone holds a session that may still be renewed.
  Future<bool> hasSession() async => await _storage.read(key: _renewalKey) != null;

  Future<AppUser> signIn(String email, String password) async {
    final response = await _api.post('/auth/app/login', {'email': email.trim().toLowerCase(), 'password': password});
    if (!response.ok) {
      throw ServerError(response.message('Could not sign in. Please try again.'), response.status);
    }
    final body = response.json;
    final user = AppUser.fromJson(body['user'] as Map<String, dynamic>);
    await _storage.write(key: _renewalKey, value: body['refresh_token'] as String);
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
    _remember(body);
    return user;
  }

  void _remember(Map<String, dynamic> body) {
    _accessToken = body['access_token'] as String;
    _expiresAt = DateTime.now().add(Duration(seconds: body['expires_in'] as int));
  }

  Future<String> _renew() async {
    final renewal = await _storage.read(key: _renewalKey);
    if (renewal == null) throw const SignedOutError('Sign in again to sync.', 'ended');
    final response = await _api.post('/auth/app/refresh', {'refresh_token': renewal});
    if (response.status == 401) {
      await _storage.delete(key: _renewalKey);
      _accessToken = null;
      final body = response.body is Map ? response.json : const <String, dynamic>{};
      throw SignedOutError(
        body['detail'] as String? ?? 'Sign in again to sync.',
        body['reason'] as String? ?? 'ended',
      );
    }
    if (!response.ok) throw ServerError(response.message('The server could not be reached.'), response.status);
    _remember(response.json);
    return _accessToken!;
  }

  /// A valid access token, renewed if needed. Throws SignedOutError or OfflineError.
  Future<String> accessToken() {
    final token = _accessToken;
    final expiresAt = _expiresAt;
    if (token != null && expiresAt != null && DateTime.now().isBefore(expiresAt.subtract(_early))) {
      return Future.value(token);
    }
    return _renewing ??= _renew().whenComplete(() => _renewing = null);
  }

  /// Choose your own password in place of a temporary one (or change it).
  /// Returns the person with the flag cleared; throws ServerError with the
  /// server's reason (e.g. the current password is wrong) or OfflineError.
  Future<AppUser> changePassword(AppUser user, String current, String chosen) async {
    final response = await _api.patch(
      '/users/${user.id}/password',
      {'current_password': current, 'new_password': chosen},
      token: await accessToken(),
    );
    if (!response.ok) throw ServerError(response.message('The password could not be changed.'), response.status);
    final changed = user.withPasswordChanged();
    await _storage.write(key: _userKey, value: jsonEncode(changed.toJson()));
    return changed;
  }

  /// Sign out on this phone (and on the server, if it can be reached).
  Future<void> signOut() async {
    final renewal = await _storage.read(key: _renewalKey);
    if (renewal != null) {
      try {
        await _api.post('/auth/app/logout', {'refresh_token': renewal});
      } on OfflineError {
        // The session still ends on the phone, and on the server when it runs out.
      }
    }
    await _storage.delete(key: _renewalKey);
    await _storage.delete(key: _userKey);
    _accessToken = null;
    _expiresAt = null;
  }
}
