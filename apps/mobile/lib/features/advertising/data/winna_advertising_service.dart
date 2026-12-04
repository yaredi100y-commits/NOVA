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

  Future<dynamic> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw Exception('WINNA server is not connected yet.');
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw Exception('Please sign in to use Promote.');
    final uri = Uri.parse('$base/api/v1/advertising$path');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json'};
    final response = method == 'GET'
        ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.post(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw Exception(message is List ? message.join(', ') :
          message?.toString() ?? 'Promote request failed (HTTP ${response.statusCode}).');
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchCampaigns() async {
    final decoded = await _request('GET', '/campaigns');
    if (decoded is! List) throw Exception('Unexpected campaigns response from WINNA server.');
    return decoded.whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createCampaign({
    required String name,
    required int totalBudgetMinor,
  }) async {
    final result = await _request('POST', '/campaigns', body: {
      'name': name, 'totalBudgetMinor': totalBudgetMinor,
    });
    if (result is! Map) throw Exception('Unexpected campaign creation response.');
    return Map<String, dynamic>.from(result);
  }

  Future<void> createCreative({
    required String campaignId,
    required String name,
    required String placement,
    required String headline,
    String? body,
    String? destinationUrl,
  }) async {
    await _request('POST', '/campaigns/$campaignId/creatives', body: {
      'name': name, 'placement': placement, 'headline': headline,
      if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
      if (destinationUrl != null && destinationUrl.trim().isNotEmpty)
        'destinationUrl': destinationUrl.trim(),
    });
  }

  Future<void> submitCampaign(String campaignId) async {
    await _request('POST', '/campaigns/$campaignId/submit');
  }

  void close() => _client.close();
}
