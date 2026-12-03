import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaStoriesException implements Exception {
  const WinnaStoriesException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WinnaStoriesService {
  WinnaStoriesService({http.Client? client, WinnaAuthService? auth})
      : _client = client ?? http.Client(),
        _auth = auth ?? WinnaAuthService();

  final http.Client _client;
  final WinnaAuthService _auth;

  String get _base => WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaStoriesException('Please sign in to use Stories.');
    }
    return token;
  }

  Uri _api(String path) {
    if (_base.isEmpty) {
      throw const WinnaStoriesException('WINNA server is not connected yet.');
    }
    return Uri.parse('$_base/api/v1/$path');
  }

  Future<List<Map<String, dynamic>>> fetchFeed({bool mine = false}) async {
    final token = await _token();
    final response = await _client.get(
      _api(mine ? 'stories/me' : 'stories/feed'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
    ).timeout(const Duration(seconds: 25));
    final value = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || value is! List) {
      throw WinnaStoriesException('Could not load Stories (HTTP ${response.statusCode}).');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createAuthorizedPlayback(String storyId) async {
    final token = await _token();
    final response = await _client.get(
      _api('stories/$storyId/playback'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 15));
    final value = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode == 403) {
      throw const WinnaStoriesException('You do not have permission to watch this Story.');
    }
    if (response.statusCode != 200 || value is! Map) {
      throw WinnaStoriesException('Could not authorize Story playback (HTTP ${response.statusCode}).');
    }
    final playlist = Uri.tryParse(value['playlistUrl']?.toString() ?? '');
    final cookie = value['cookieHeader']?.toString().trim() ?? '';
    final lifetime = int.tryParse(value['expiresInSeconds']?.toString() ?? '') ?? 0;
    if (value['playbackType'] != 'HLS' || playlist == null ||
        playlist.scheme != 'https' || playlist.host.isEmpty ||
        cookie.isEmpty || cookie.contains('\\r') || cookie.contains('\\n') ||
        lifetime < 30 || lifetime > 86400) {
      throw const WinnaStoriesException('The server returned invalid Story playback credentials.');
    }
    return {'url': playlist.toString(), 'headers': {'Cookie': cookie}};
  }

  Future<Map<String, dynamic>> fetchViewers(String storyId) async {
    final token = await _token();
    final response = await _client.get(
      _api('stories/$storyId/views'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 20));
    final value = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || value is! Map) {
      throw WinnaStoriesException('Could not load Story viewers (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<void> markViewed(String storyId) async {
    final token = await _token();
    final response = await _client.post(
      _api('stories/$storyId/view'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WinnaStoriesException('Could not record Story view (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> publishStory({
    required File file,
    required String expiry,
    String caption = '',
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final extension = filename.contains('.')
        ? filename.substring(filename.lastIndexOf('.')).toLowerCase()
        : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      '.mp4' => 'video/mp4',
      '.webm' => 'video/webm',
      _ => throw const WinnaStoriesException('Choose JPG, PNG, WEBP, MP4 or WEBM.'),
    };
    final size = await file.length();
    final maxBytes = mimeType.startsWith('image/')
        ? 10 * 1024 * 1024
        : 500 * 1024 * 1024;
    if (size <= 0 || size > maxBytes) {
      throw WinnaStoriesException(mimeType.startsWith('image/')
          ? 'Images must be 10 MB or smaller.'
          : 'Videos must be 500 MB or smaller.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client.post(
      _api('media/uploads'),
      headers: headers,
      body: jsonEncode({
        'purpose': 'CONTENT',
        'mimeType': mimeType,
        'sizeBytes': size,
        'filename': filename,
      }),
    ).timeout(const Duration(seconds: 30));
    final initData = init.body.isEmpty ? null : jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaStoriesException('Could not prepare upload (HTTP ${init.statusCode}).');
    }
    final uploadUrl = initData['uploadUrl']?.toString();
    final asset = initData['asset'] is Map
        ? Map<String, dynamic>.from(initData['asset'] as Map)
        : <String, dynamic>{};
    final assetId = asset['id']?.toString();
    final requiredHeaders = initData['requiredHeaders'] is Map
        ? Map<String, dynamic>.from(initData['requiredHeaders'] as Map)
        : <String, dynamic>{};
    if (uploadUrl == null || assetId == null) {
      throw const WinnaStoriesException('Upload service returned incomplete details.');
    }

    onProgress?.call(0, 'Uploading…');
    final uploadRequest = http.StreamedRequest('PUT', Uri.parse(uploadUrl))
      ..contentLength = size;
    uploadRequest.headers.addAll(
      requiredHeaders.map((key, value) => MapEntry(key, value.toString())),
    );
    final uploadResponseFuture = _client.send(uploadRequest);
    var sentBytes = 0;
    await for (final chunk in file.openRead()) {
      uploadRequest.sink.add(chunk);
      sentBytes += chunk.length;
      onProgress?.call((sentBytes / size).clamp(0.0, 1.0).toDouble(), 'Uploading…');
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 10)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaStoriesException('Media upload failed (HTTP ${put.statusCode}).');
    }

    onProgress?.call(null, 'Processing and checking media…');
    final complete = await _client.post(
      _api('media/uploads/$assetId/complete'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 30));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaStoriesException('Could not complete media upload (HTTP ${complete.statusCode}).');
    }

    var ready = false;
    for (var attempt = 0; attempt < 180; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client.get(
        _api('media/$assetId'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = status.body.isEmpty ? null : jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        ready = true;
        break;
      }
      if (value is Map && ['REJECTED', 'DELETED', 'FAILED'].contains(value['status'])) {
        throw const WinnaStoriesException('This media did not pass WINNA security checks.');
      }
    }
    if (!ready) {
      throw const WinnaStoriesException('Media processing is taking too long. Please try again later.');
    }

    onProgress?.call(1, 'Publishing Story…');
    final create = await _client.post(
      _api('stories'),
      headers: headers,
      body: jsonEncode({
        'mediaAssetId': assetId,
        'expiry': expiry,
        if (caption.trim().isNotEmpty) 'caption': caption.trim(),
      }),
    ).timeout(const Duration(seconds: 30));
    final story = create.body.isEmpty ? null : jsonDecode(create.body);
    if (create.statusCode < 200 || create.statusCode >= 300 || story is! Map) {
      final message = story is Map ? story['message'] : null;
      throw WinnaStoriesException(message?.toString() ??
          'Could not publish Story (HTTP ${create.statusCode}).');
    }
    return Map<String, dynamic>.from(story);
  }

  void close() {
    _client.close();
    _auth.close();
  }
}
