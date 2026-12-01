import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaProfileException implements Exception {
  const WinnaProfileException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WinnaProfileService {
  WinnaProfileService({http.Client? client, WinnaAuthService? auth})
      : _client = client ?? http.Client(), _auth = auth ?? WinnaAuthService();
  final http.Client _client;
  final WinnaAuthService _auth;

  Uri _uri(String path) {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    return Uri.parse(base + '/api/v1/users/me/profile' + path);
  }

  Future<Map<String, dynamic>> _request(String method, {String path = '', Map<String, dynamic>? body}) async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw const WinnaProfileException('Please sign in to view your profile.');
    final headers = <String, String>{'Accept': 'application/json', 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + token};
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      } else {
        response = await _client.patch(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
      }
      final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(message is List ? message.join(', ') : message?.toString() ?? 'Profile request failed (' + response.statusCode.toString() + ').');
      }
      if (decoded is! Map<String, dynamic>) throw const WinnaProfileException('WINNA returned an invalid profile response.');
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException('WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException('Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({required String displayName, required String username, required String bio, required String accountType, required String preferredLanguage, required bool isPrivate}) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  void close() => _client.close();
}