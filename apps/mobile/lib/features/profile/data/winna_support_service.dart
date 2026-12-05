import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaSupportService {
  WinnaSupportService({http.Client? client, WinnaAuthService? auth})
      : _client = client ?? http.Client(),
        _auth = auth ?? WinnaAuthService();

  final http.Client _client;
  final WinnaAuthService _auth;

  Uri _uri(String path) {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw Exception('WINNA server is not connected yet.');
    return Uri.parse('$base/api/v1/support/$path');
  }

  Future<Map<String, String>> _headers() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in to contact WINNA Support.');
    }
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  dynamic _decode(http.Response response) {
    final value = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = value is Map ? value['message'] : null;
      throw Exception(message is List ? message.join(', ') :
        message?.toString() ?? 'Support request failed (HTTP ${response.statusCode}).');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> listTickets() async {
    final response = await _client.get(_uri('tickets'), headers: await _headers())
        .timeout(const Duration(seconds: 20));
    final value = _decode(response);
    if (value is! List) throw Exception('Invalid support ticket response.');
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> getTicket(String id) async {
    final response = await _client.get(_uri('tickets/${Uri.encodeComponent(id)}'),
      headers: await _headers()).timeout(const Duration(seconds: 20));
    final value = _decode(response);
    if (value is! Map) throw Exception('Invalid support ticket response.');
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> createTicket({
    required String category,
    required String subject,
    required String message,
  }) async {
    final response = await _client.post(_uri('tickets'), headers: await _headers(),
      body: jsonEncode({'category': category, 'subject': subject, 'message': message}))
      .timeout(const Duration(seconds: 20));
    final value = _decode(response);
    if (value is! Map) throw Exception('Invalid support ticket response.');
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> sendMessage(String id, String message) async {
    final response = await _client.post(
      _uri('tickets/${Uri.encodeComponent(id)}/messages'),
      headers: await _headers(),
      body: jsonEncode({'message': message}),
    ).timeout(const Duration(seconds: 20));
    final value = _decode(response);
    if (value is! Map) throw Exception('Invalid support ticket response.');
    return Map<String, dynamic>.from(value);
  }
}
