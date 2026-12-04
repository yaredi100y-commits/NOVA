import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaAdvertisingService {
  WinnaAdvertisingService({http.Client? client, WinnaAuthService? auth})
      : _client = client ?? http.Client(),
        _auth = auth ?? WinnaAuthService();
  final http.Client _client;
  final WinnaAuthService _auth;

  Future<List<Map<String, dynamic>>> fetchCampaigns() async {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw Exception('WINNA server is not connected yet.');
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw Exception('Please sign in to use Promote.');
    final response = await _client.get(
      Uri.parse('$base/api/v1/advertising/campaigns'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw Exception(message is List ? message.join(', ') :
          message?.toString() ?? 'Could not load Promote campaigns (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }
  void close() => _client.close();
}
