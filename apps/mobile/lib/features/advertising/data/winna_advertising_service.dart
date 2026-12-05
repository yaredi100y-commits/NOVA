import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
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


  Future<dynamic> _mediaRequest(String method, String path, {Map<String, dynamic>? body}) async {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+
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
    String? mediaAssetId,
  }) async {
    await _request('POST', '/campaigns/$campaignId/creatives', body: {
      'name': name, 'placement': placement, 'headline': headline,
      if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
      if (destinationUrl != null && destinationUrl.trim().isNotEmpty)
        'destinationUrl': destinationUrl.trim(),
      if (mediaAssetId != null && mediaAssetId.isNotEmpty) 'mediaAssetId': mediaAssetId,
    });
  }

  Future<void> submitCampaign(String campaignId) async {
    await _request('POST', '/campaigns/$campaignId/submit');
  }

  void close() => _client.close();
}
), '');
    if (base.isEmpty) throw Exception('WINNA server is not connected yet.');
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw Exception('Please sign in to upload ad media.');
    final uri = Uri.parse('$base/api/v1/media$path');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json'};
    final response = method == 'GET'
      ? await _client.get(uri, headers: headers).timeout(const Duration(seconds: 30))
      : await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 30));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw Exception(message is List ? message.join(', ') : message?.toString() ?? 'Media request failed (HTTP ${response.statusCode}).');
    }
    return decoded;
  }

  Future<String> uploadCreativeMedia({
    required Uint8List bytes, required String filename, required String mimeType,
    void Function(double progress, String status)? onProgress,
  }) async {
    if (bytes.isEmpty) throw Exception('The selected file is empty.');
    final created = await _mediaRequest('POST', '/uploads', body: {
      'purpose': 'AD_CREATIVE', 'mimeType': mimeType, 'sizeBytes': bytes.length, 'filename': filename,
    });
    if (created is! Map || created['asset'] is! Map || created['uploadUrl'] is! String || created['requiredHeaders'] is! Map) {
      throw Exception('WINNA returned invalid upload instructions.');
    }
    final asset = Map<String, dynamic>.from(created['asset'] as Map);
    final assetId = asset['id']?.toString();
    if (assetId == null || assetId.isEmpty) throw Exception('Upload asset ID is missing.');
    final request = http.StreamedRequest('PUT', Uri.parse(created['uploadUrl'] as String));
    request.headers.addAll(Map<String, dynamic>.from(created['requiredHeaders'] as Map)
      .map((key, value) => MapEntry(key, value.toString())));
    request.contentLength = bytes.length;
    const chunkSize = 256 * 1024;
    final chunks = <List<int>>[];
    for (var offset=0; offset<bytes.length; offset+=chunkSize) {
      final end = offset+chunkSize < bytes.length ? offset+chunkSize : bytes.length;
      chunks.add(bytes.sublist(offset,end));
    }
    var sent=0;
    onProgress?.call(0.03,'Uploading media');
    await request.sink.addStream(Stream<List<int>>.fromIterable(chunks).map((chunk) {
      sent += chunk.length;
      onProgress?.call(0.05 + 0.75*sent/bytes.length,'Uploading media');
      return chunk;
    }));
    await request.sink.close();
    final uploadResponse = await _client.send(request).timeout(const Duration(minutes:10));
    if (uploadResponse.statusCode<200 || uploadResponse.statusCode>=300) {
      throw Exception('Secure storage upload failed (HTTP ${uploadResponse.statusCode}).');
    }
    onProgress?.call(0.83,'Verifying uploaded file');
    await _mediaRequest('POST','/uploads/$assetId/complete');
    onProgress?.call(0.88,'Security scan and processing');
    final deadline=DateTime.now().add(const Duration(minutes:10));
    while(DateTime.now().isBefore(deadline)) {
      final value=await _mediaRequest('GET','/$assetId');
      if(value is! Map) throw Exception('WINNA returned invalid media status.');
      final status=value['status']?.toString().toUpperCase();
      if(status=='READY') { onProgress?.call(1,'Media is ready'); return assetId; }
      if(status=='REJECTED' || status=='DELETED') throw Exception('Media did not pass security and processing checks.');
      await Future<void>.delayed(const Duration(seconds:3));
    }
    throw Exception('Media processing is taking longer than expected. Refresh later to check its status.');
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
