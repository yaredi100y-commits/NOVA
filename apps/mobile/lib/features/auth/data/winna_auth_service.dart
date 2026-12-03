import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';

class WinnaAuthException implements Exception {
  const WinnaAuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WinnaAuthService {
  WinnaAuthService({http.Client? client, FlutterSecureStorage? storage, String? baseUrl})
      : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage(),
        _baseUrl = baseUrl;

  final http.Client _client;
  final FlutterSecureStorage _storage;
  final String? _baseUrl;

  Uri _uri(String path) {
    final base = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (base.isEmpty) {
      throw const WinnaAuthException('WINNA server is not connected yet. Please try again later.');
    }
    return Uri.parse('${base.replaceFirst(RegExp(r'/+$'), '')}/api/v1/$path');
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    try {
      final response = await _client.post(
        _uri(path),
        headers: const {'Accept': 'application/json', 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 15));
      final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaAuthException('Server returned an invalid response.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded['message'];
        throw WinnaAuthException('HTTP ${response.statusCode}: ${message is List ? message.join(', ') : message?.toString() ?? 'Request failed. Please try again.'}');
      }
      return decoded;
    } on WinnaAuthException {
      rethrow;
    } on FormatException {
      throw const WinnaAuthException('Server returned an invalid response.');
    } on Exception catch (error) {
      throw WinnaAuthException('Could not connect to WINNA: $error');
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    required String username,
    required String dateOfBirth,
    required bool termsAccepted,
    required bool privacyAccepted,
  }) async {
    await _post('auth/register', {
      'email': email.trim(),
      'password': password,
      'displayName': displayName.trim(),
      'username': username.trim(),
      'dateOfBirth': dateOfBirth,
      'termsAccepted': termsAccepted,
      'privacyAccepted': privacyAccepted,
    });
  }

  Future<void> verifyEmail({required String email, required String code}) async {
    final result = await _post('auth/verify-email', {
      'email': email.trim(),
      'code': code.trim(),
    });
    final access = result['accessToken']?.toString();
    final refresh = result['refreshToken']?.toString();
    if (access == null || refresh == null || access.isEmpty || refresh.isEmpty) {
      throw const WinnaAuthException('Email was verified, but the server did not create a valid session. Please sign in.');
    }
    await _storage.write(key: 'winna_access_token', value: access);
    await _storage.write(key: 'winna_refresh_token', value: refresh);
  }

  Future<void> resendVerification({required String email}) async {
    await _post('auth/resend-verification', {'email': email.trim()});
  }

  Future<void> requestPasswordReset({required String email}) async {
    await _post('auth/password/forgot', {'email': email.trim()});
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _post('auth/password/reset', {
      'email': email.trim(),
      'code': code.trim(),
      'newPassword': newPassword,
    });
  }

  Future<void> login({required String email, required String password}) async {
    final result = await _post('auth/login', {'email': email.trim(), 'password': password});
    final access = result['accessToken']?.toString();
    final refresh = result['refreshToken']?.toString();
    if (access == null || refresh == null || access.isEmpty || refresh.isEmpty) {
      throw const WinnaAuthException('The server did not return a valid sign-in session.');
    }
    await _storage.write(key: 'winna_access_token', value: access);
    await _storage.write(key: 'winna_refresh_token', value: refresh);
  }

  Future<bool> hasSession() async {
    final refresh = await _storage.read(key: 'winna_refresh_token');
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final result = await _post('auth/refresh', {'refreshToken': refresh});
      final access = result['accessToken']?.toString();
      final nextRefresh = result['refreshToken']?.toString();
      if (access == null || nextRefresh == null || access.isEmpty || nextRefresh.isEmpty) {
        await clearSession();
        return false;
      }
      await _storage.write(key: 'winna_access_token', value: access);
      await _storage.write(key: 'winna_refresh_token', value: nextRefresh);
      return true;
    } on WinnaAuthException catch (error) {
      if (error.message.startsWith('HTTP 401:')) await clearSession();
      return false;
    }
  }

  Future<void> logout() async {
    final refresh = await _storage.read(key: 'winna_refresh_token');
    if (refresh != null && refresh.isNotEmpty) {
      try {
        await _post('auth/logout', {'refreshToken': refresh});
      } finally {
        await clearSession();
      }
    } else {
      await clearSession();
    }
  }

  Future<void> clearSession() async {
    await _storage.delete(key: 'winna_access_token');
    await _storage.delete(key: 'winna_refresh_token');
  }

  Future<String?> accessToken() => _storage.read(key: 'winna_access_token');

  void close() => _client.close();
}
