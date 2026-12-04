import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaSecurityException implements Exception {
  const WinnaSecurityException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WinnaSecurityService {
  WinnaSecurityService({WinnaAuthService? auth, http.Client? client, String? baseUrl})
      : _auth = auth ?? WinnaAuthService(),
        _client = client ?? http.Client(),
        _baseUrl = baseUrl;

  final WinnaAuthService _auth;
  final http.Client _client;
  final String? _baseUrl;

  Uri _uri(String path) {
    final base = (_baseUrl ?? WinnaApiConfig.baseUrl).trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw const WinnaSecurityException('WINNA server is not connected yet.');
    return Uri.parse('$base/api/v1/auth/$path');
  }

  Future<dynamic> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaSecurityException('Please sign in again to manage account security.');
    }
    final headers = <String, String>{'Accept': 'application/json', 'Content-Type': 'application/json', 'Authorization': 'Bearer $token'};
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      } else if (method == 'DELETE') {
        response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
      } else {
        response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
      }
      final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaSecurityException(message is List ? message.join(', ') : message?.toString() ?? 'Security request failed (HTTP ${response.statusCode}).');
      }
      return decoded;
    } on WinnaSecurityException {
      rethrow;
    } on FormatException {
      throw const WinnaSecurityException('WINNA returned an invalid security response.');
    } on Exception catch (error) {
      throw WinnaSecurityException('Could not connect to WINNA: $error');
    }
  }

  Future<List<Map<String, dynamic>>> fetchSessions() async {
    final value = await _request('GET', 'sessions');
    if (value is! List) throw const WinnaSecurityException('WINNA returned an invalid sessions list.');
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<bool> revokeSession(String sessionId) async {
    final value = await _request('DELETE', 'sessions/${Uri.encodeComponent(sessionId)}');
    return value is Map && value['revoked'] == true;
  }

  Future<int> revokeOtherSessions() async {
    final value = await _request('DELETE', 'sessions/others');
    if (value is! Map || value['revokedSessions'] is! num) return 0;
    return (value['revokedSessions'] as num).toInt();
  }

  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    await _request('POST', 'password/change', body: {'currentPassword': currentPassword, 'newPassword': newPassword});
  }

  void close() => _client.close();
}
