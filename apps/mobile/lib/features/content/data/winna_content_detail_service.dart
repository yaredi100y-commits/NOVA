import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:winna_mobile/features/feed/data/public_feed_service.dart';
import 'package:winna_mobile/core/network/winna_api_config.dart';

class WinnaContentDetailService {
  WinnaContentDetailService({http.Client? client, FlutterSecureStorage? storage})
      : _client = client ?? http.Client(), _storage = storage ?? const FlutterSecureStorage();
  final http.Client _client;
  final FlutterSecureStorage _storage;

  Future<PublicContentItem> fetch(String id) async {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw StateError('WINNA server is not connected.');
    final token = await _storage.read(key: 'winna_access_token');
    if (token == null || token.isEmpty) throw StateError('Sign in to view this content.');
    final response = await _client.get(Uri.parse('$base/api/v1/content/$id'),
      headers: {'Accept':'application/json','Authorization':'Bearer $token'})
      .timeout(const Duration(seconds:15));
    if (response.statusCode == 403 || response.statusCode == 404) {
      throw StateError('This content is unavailable or you do not have permission to view it.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Could not load content (HTTP ${response.statusCode}).');
    }
    final data = jsonDecode(response.body);
    if (data is! Map) throw const FormatException('Invalid content response.');
    return PublicContentItem.fromJson(Map<String,dynamic>.from(data));
  }
  void close() => _client.close();
}