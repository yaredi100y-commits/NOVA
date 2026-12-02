import 'dart:convert';
import 'dart:io';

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
  WinnaProfileService({http.Client? client, WinnaAuthService? auth, String? baseUrl})
      : _client = client ?? http.Client(),
        _auth = auth ?? WinnaAuthService(),
        _baseUrl = baseUrl;

  final http.Client _client;
  final WinnaAuthService _auth;
  final String? _baseUrl;

  String get _base =>
      (_baseUrl ?? WinnaApiConfig.baseUrl).trim().replaceFirst(RegExp(r'/+
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/users/me/profile' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) {
      throw const WinnaProfileException('Please sign in to view your profile.');
    }
    return token;
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
      } else if (method == 'PUT') {
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      } else {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 20));
      }
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaProfileException(
          message is List
              ? message.join(', ')
              : message?.toString() ??
                  'Profile request failed (' +
                      response.statusCode.toString() +
                      ').',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const WinnaProfileException(
            'WINNA returned an invalid profile response.');
      }
      return decoded;
    } on WinnaProfileException {
      rethrow;
    } on FormatException {
      throw const WinnaProfileException(
          'WINNA returned unreadable profile data.');
    } on Exception catch (error) {
      throw WinnaProfileException(
          'Could not connect to WINNA: ' + error.toString());
    }
  }

  Future<Map<String, dynamic>> fetchMyStats() async {
    final token = await _token();
    final response = await _client.get(
      _uri('/stats'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load profile statistics (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('Invalid profile statistics response.');
    }
    return value;
  }

  Future<List<Map<String, dynamic>>> fetchMyContent() async {
    final token = await _token();
    final base = _base;
    if (base.isEmpty) throw const WinnaProfileException('WINNA server is not connected yet.');
    final response = await _client.get(
      Uri.parse(base + '/api/v1/content/me'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw WinnaProfileException('Could not load your content (HTTP ${response.statusCode}).');
    }
    final value = jsonDecode(response.body);
    if (value is! List) {
      throw const WinnaProfileException('Invalid profile content response.');
    }
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowUsers({
    required String userId,
    required String relation,
  }) async {
    if (relation != 'followers' && relation != 'following') {
      throw const WinnaProfileException('Unsupported follow list.');
    }
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/' + relation),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load $relation (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const WinnaProfileException('WINNA returned an invalid follow list.');
    }
    return decoded.whereType<Map>().map((entry) {
      final value = Map<String, dynamic>.from(entry);
      final key = relation == 'followers' ? 'sender' : 'recipient';
      final user = value[key];
      return user is Map ? Map<String, dynamic>.from(user) : <String, dynamic>{};
    }).where((user) => user['id'] != null && user['profile'] is Map).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchFollowRequests() async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/me/follow-requests'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      throw WinnaProfileException('Could not load follow requests (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<void> respondToFollowRequest(String requestId, {required bool accept}) async {
    final token = await _token();
    final action = accept ? 'accept' : 'decline';
    final response = await _client.post(
      Uri.parse(_base + '/api/v1/users/me/follow-requests/' + requestId + '/' + action),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not update follow request (HTTP ${response.statusCode}).');
    }
  }

  Future<Map<String, dynamic>> fetchPublicProfile(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}');

  Future<Map<String, dynamic>> fetchPublicProfileStats(String username) =>
      _request('GET', path: '/${Uri.encodeComponent(username)}/stats');

  Future<List<Map<String, dynamic>>> fetchPublicProfileContent(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/users/' + userId),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! List) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load profile content (HTTP ${response.statusCode}).');
    }
    return decoded.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchContentDetail(String contentId) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/content/' + Uri.encodeComponent(contentId)),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 25));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Could not load content (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> reportVideo({
    required String contentId,
    required String reason,
    String? description,
  }) => _engagementRequest('POST', '/moderation/reports', body: {
    'targetType': 'VIDEO',
    'targetId': contentId,
    'reason': reason,
    if (description != null && description.trim().isNotEmpty)
      'description': description.trim(),
  });

  Future<Map<String, dynamic>> fetchContentEngagement(String contentId) async {
    return _engagementRequest('GET', '/content/$contentId/engagement');
  }

  Future<Map<String, dynamic>> recordContentShare(String contentId) =>
      _engagementRequest('POST', '/content/$contentId/share');

  Future<Map<String, dynamic>> fetchCommentContext(String commentId) =>
      _engagementRequest('GET', '/comments/${Uri.encodeComponent(commentId)}/context');

  Future<Map<String, dynamic>> fetchContentCommentsPage(
    String contentId, {String? cursor}
  ) async {
    final query = <String, String>{'limit': '20'};
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
    final uri = Uri(path: '/content/$contentId/comments', queryParameters: query);
    final result = await _engagementRequest('GET', uri.toString());
    final items = result['items'];
    return {
      'items': items is List
          ? items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[],
      'nextCursor': result['nextCursor']?.toString(),
    };
  }

  Future<List<Map<String, dynamic>>> fetchContentComments(String contentId) async {
    final page = await fetchContentCommentsPage(contentId);
    return page['items'] as List<Map<String, dynamic>>;
  }

  Future<List<Map<String, dynamic>>> fetchSavedContent() async {
    final result = await _engagementRequest('GET', '/saved-content');
    final items = result['items'];
    if (items is! List) return [];
    return items.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<Map<String, dynamic>> saveContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/save');

  Future<Map<String, dynamic>> removeSavedContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/save');

  Future<Map<String, dynamic>> likeContent(String contentId) =>
      _engagementRequest('PUT', '/content/$contentId/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeContent(String contentId) =>
      _engagementRequest('DELETE', '/content/$contentId/reaction');

  Future<Map<String, dynamic>> createContentComment(String contentId, String body) =>
      _engagementRequest('POST', '/content/$contentId/comments', body: {'body': body});

  Future<Map<String, dynamic>> createCommentReply(String commentId, String body) =>
      _engagementRequest('POST', '/comments/${Uri.encodeComponent(commentId)}/replies', body: {'body': body});

  Future<Map<String, dynamic>> likeComment(String commentId) =>
      _engagementRequest('PUT', '/comments/${Uri.encodeComponent(commentId)}/reaction', body: {'type': 'LIKE'});

  Future<Map<String, dynamic>> unlikeComment(String commentId) =>
      _engagementRequest('DELETE', '/comments/${Uri.encodeComponent(commentId)}/reaction');

  Future<Map<String, dynamic>> _engagementRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    final uri = Uri.parse('$_base/api/v1/$path');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
    } else if (method == 'PUT') {
      response = await _client.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Engagement request failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchFollowStatus(String userId) async {
    final token = await _token();
    final response = await _client.get(
      Uri.parse(_base + '/api/v1/users/' + userId + '/follow-status'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer ' + token},
    ).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      throw WinnaProfileException('Could not load follow status (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> followUser(String userId) =>
      _followRequest(userId, follow: true);

  Future<Map<String, dynamic>> unfollowUser(String userId) =>
      _followRequest(userId, follow: false);

  Future<Map<String, dynamic>> _followRequest(String userId, {required bool follow}) async {
    final token = await _token();
    final uri = Uri.parse(_base + '/api/v1/users/' + userId + '/follow');
    final headers = {'Accept': 'application/json', 'Authorization': 'Bearer ' + token};
    final response = follow
        ? await _client.post(uri, headers: headers).timeout(const Duration(seconds: 20))
        : await _client.delete(uri, headers: headers).timeout(const Duration(seconds: 20));
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || decoded is! Map) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(message is List ? message.join(', ') :
        message?.toString() ?? 'Follow action failed (HTTP ${response.statusCode}).');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Map<String, dynamic>> fetchMyProfile() => _request('GET');

  Future<Map<String, dynamic>> updateMyProfile({
    required String displayName,
    required String username,
    required String bio,
    required String accountType,
    required String preferredLanguage,
    required bool isPrivate,
  }) =>
      _request('PATCH', body: {
        'displayName': displayName.trim(),
        'username': username.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': bio.trim(),
        'accountType': accountType,
        'preferredLanguage': preferredLanguage,
        'isPrivate': isPrivate,
      });

  Future<Map<String, dynamic>> uploadProfileImage(
    File file, {
    required String purpose,
    void Function(double? progress, String stage)? onProgress,
  }) async {
    final filename = file.path.split(RegExp(r'[/\\]')).last;
    final dot = filename.lastIndexOf('.');
    final extension =
        dot >= 0 ? filename.substring(dot).toLowerCase() : '';
    final mimeType = switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw const WinnaProfileException(
          'Choose a JPG, PNG or WEBP image.'),
    };
    final size = await file.length();
    if (size <= 0 || size > 10 * 1024 * 1024) {
      throw const WinnaProfileException(
          'Profile images must be smaller than 10 MB.');
    }

    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final headers = {
      'Authorization': 'Bearer ' + token,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final init = await _client
        .post(
          _mediaUri('/uploads'),
          headers: headers,
          body: jsonEncode({
            'purpose': purpose,
            'mimeType': mimeType,
            'sizeBytes': size,
            'filename': filename,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaProfileException(
          'Could not prepare profile image upload (' +
              init.statusCode.toString() +
              ').');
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
      throw const WinnaProfileException(
          'Upload service returned incomplete details.');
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
      onProgress?.call(
        (sentBytes / size).clamp(0.0, 1.0).toDouble(),
        'Uploading…',
      );
    }
    await uploadRequest.sink.close();
    final put = await http.Response.fromStream(
      await uploadResponseFuture.timeout(const Duration(minutes: 3)),
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw WinnaProfileException(
          'Profile image upload failed (' + put.statusCode.toString() + ').');
    }

    onProgress?.call(null, 'Processing and checking image…');
    final complete = await _client
        .post(
          _mediaUri('/uploads/' + assetId + '/complete'),
          headers: {
            'Authorization': 'Bearer ' + token,
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaProfileException(
          'Could not finish profile image upload (' +
              complete.statusCode.toString() +
              ').');
    }

    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client
          .get(
            _mediaUri('/' + assetId),
            headers: {
              'Authorization': 'Bearer ' + token,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Saving profile image…');
        return _request(
          'PUT',
          path: '/' + purpose.toLowerCase(),
          body: {'assetId': assetId},
        );
      }
      if (value is Map &&
          (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaProfileException(
            'This image did not pass WINNA media checks.');
      }
    }
    throw const WinnaProfileException(
        'Image is still being checked. Please try again shortly.');
  }


  Uri _playlistsUri(String path) {
    if (_base.isEmpty) {
      throw const WinnaProfileException('WINNA server is not connected yet.');
    }
    return Uri.parse(_base + '/api/v1/playlists' + path);
  }

  Future<dynamic> _playlistRequest(
    String method, {
    String path = '',
    Map<String, dynamic>? body,
  }) async {
    final token = await _token();
    final uri = _playlistsUri(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + token,
    };
    late http.Response response;
    if (method == 'GET') {
      response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    } else if (method == 'POST') {
      response = await _client.post(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else if (method == 'PATCH') {
      response = await _client.patch(uri, headers: headers,
          body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
    } else {
      response = await _client.delete(uri, headers: headers)
          .timeout(const Duration(seconds: 20));
    }
    final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message'] : null;
      throw WinnaProfileException(
        message is List ? message.join(', ') :
        message?.toString() ?? 'Playlist request failed (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  Future<List<Map<String, dynamic>>> fetchMyPlaylists() async {
    final value = await _playlistRequest('GET');
    if (value is! List) {
      throw const WinnaProfileException('WINNA returned invalid playlist data.');
    }
    return value.whereType<Map>().map((item) =>
        Map<String, dynamic>.from(item)).toList(growable: false);
  }

  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String description = '',
    String visibility = 'PRIVATE',
  }) async {
    final value = await _playlistRequest('POST', body: {
      'name': name.trim(),
      'description': description.trim(),
      'visibility': visibility,
    });
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<Map<String, dynamic>> fetchPlaylist(String playlistId) async {
    final value = await _playlistRequest('GET', path: '/' + playlistId);
    if (value is! Map<String, dynamic>) {
      throw const WinnaProfileException('WINNA returned an invalid playlist.');
    }
    return value;
  }

  Future<void> addContentToPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('POST', path: '/$playlistId/items',
        body: {'contentId': contentId});
  }

  Future<void> removeContentFromPlaylist(String playlistId, String contentId) async {
    await _playlistRequest('DELETE', path: '/$playlistId/items/$contentId');
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistRequest('DELETE', path: '/' + playlistId);
  }

  void close() => _client.close();
}
