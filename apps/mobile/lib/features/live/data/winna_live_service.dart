import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaLiveService {
  WinnaLiveService({WinnaAuthService? auth, http.Client? client})
      : _auth = auth ?? WinnaAuthService(),
        _client = client ?? http.Client();

  final WinnaAuthService _auth;
  final http.Client _client;

  Uri _uri(String path) {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw StateError('WINNA server is not configured.');
    return Uri.parse('$base/api/v1/live/$path');
  }

  Future<dynamic> _request(String method, String path,
      {Map<String, dynamic>? body}) async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw StateError('Please sign in again to use Live.');
    }
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    final response = await (method == 'GET'
            ? _client.get(_uri(path), headers: headers)
            : _client.post(_uri(path), headers: headers, body: jsonEncode(body ?? {})))
        .timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (decoded is! Map && decoded is! List) {
      throw const FormatException('Invalid Live response from WINNA server.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      final detail = message is List ? message.join(', ') : message?.toString();
      throw Exception(detail ?? 'Live request failed (' + response.statusCode.toString() + ').');
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchActive() async {
    final result = await _request('GET', 'active');
    final raw = result is List
        ? result
        : result['sessions'] ?? result['data'] ?? result['items'] ?? result['results'];
    if (raw is! List) return [];
    return raw.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> start({String? title}) async {
    final result = await _request('POST', 'start', body: {
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    });
    if (result is! Map) throw const FormatException('Invalid Live start response.');
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> join(String sessionId) async {
    final result = await _request('POST', Uri.encodeComponent(sessionId) + '/join');
    if (result is! Map) throw const FormatException('Invalid Live join response.');
    return Map<String, dynamic>.from(result);
  }

  Future<void> end() async {
    await _request('POST', 'end');
  }

  Future<void> close() async {
    _client.close();
    _auth.close();
  }
}
