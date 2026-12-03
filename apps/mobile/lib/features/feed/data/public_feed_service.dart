import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';

class PublicFeedException implements Exception {
  const PublicFeedException(this.message);
  final String message;

  @override
  String toString() => message;
}

class PublicContentItem {
  const PublicContentItem({
    required this.id,
    required this.type,
    this.title,
    this.body,
    this.authorId,
    this.authorName,
    this.username,
    this.avatarUrl,
    this.isLive = false,
    this.isOnline = false,
    this.mediaUrl,
    this.thumbnailUrl,
    this.mimeType,
    this.durationSeconds,
    this.allowDownloads = true,
  });

  final String id;
  final String type;
  final String? title;
  final String? body;
  final String? authorId;
  final String? authorName;
  final String? username;
  final String? avatarUrl;
  final bool isLive;
  final bool isOnline;
  final String? mediaUrl;
  final String? thumbnailUrl;
  final String? mimeType;
  final int? durationSeconds;
  final bool allowDownloads;

  PublicContentItem copyWithPresence({required bool isLive, required bool isOnline}) => PublicContentItem(
    id: id, type: type, title: title, body: body, authorId: authorId,
    authorName: authorName, username: username, avatarUrl: avatarUrl,
    isLive: isLive, isOnline: isOnline, mediaUrl: mediaUrl,
    thumbnailUrl: thumbnailUrl, mimeType: mimeType,
    durationSeconds: durationSeconds, allowDownloads: allowDownloads,
  );

  factory PublicContentItem.fromJson(Map<String, dynamic> json) {
    final author = json['author'] is Map
        ? Map<String, dynamic>.from(json['author'] as Map)
        : <String, dynamic>{};
    final profile = author['profile'] is Map
        ? Map<String, dynamic>.from(author['profile'] as Map)
        : <String, dynamic>{};
    final media = json['media'] is Map
        ? Map<String, dynamic>.from(json['media'] as Map)
        : <String, dynamic>{};
    return PublicContentItem(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'POST',
      title: json['title']?.toString(),
      body: json['body']?.toString(),
      authorId: author['id']?.toString(),
      authorName: profile['displayName']?.toString(),
      username: profile['username']?.toString(),
      avatarUrl: (profile['avatarUrl'] ?? profile['avatar_url'] ?? author['avatarUrl'] ?? author['avatar_url'])?.toString(),
      isLive: profile['isLive'] == true || profile['isLive']?.toString().toLowerCase() == 'true' || author['isLive'] == true || author['isLive']?.toString().toLowerCase() == 'true',
      isOnline: profile['isOnline'] == true || profile['isOnline']?.toString().toLowerCase() == 'true' || author['isOnline'] == true || author['isOnline']?.toString().toLowerCase() == 'true',
      mediaUrl: (media['mediaUrl'] ?? media['url'])?.toString(),
      thumbnailUrl: (media['thumbnailUrl'] ?? media['thumbnail_url'])?.toString(),
      mimeType: media['mimeType']?.toString(),
      durationSeconds: int.tryParse(media['durationSeconds']?.toString() ?? ''),
      allowDownloads: json['allowDownloads'] != false,
    );
  }
}

class PublicFeedPage {
  const PublicFeedPage({required this.items, this.nextCursor});
  final List<PublicContentItem> items;
  final String? nextCursor;

  factory PublicFeedPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    if (rawItems is! List) {
      throw const FormatException('Feed response is missing its items list.');
    }
    return PublicFeedPage(
      items: rawItems
          .whereType<Map>()
          .map((item) => PublicContentItem.fromJson(
                Map<String, dynamic>.from(item),
              ))
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false),
      nextCursor: json['nextCursor']?.toString(),
    );
  }
}

class WatchPlaybackAuthorization {
  const WatchPlaybackAuthorization({
    required this.url,
    required this.headers,
    required this.expiresInSeconds,
    this.expiresAt,
  });

  final String url;
  final Map<String, String> headers;
  final int expiresInSeconds;
  final DateTime? expiresAt;
}

class PublicFeedService {
  PublicFeedService({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl;

  final http.Client _client;
  final String? _baseUrl;

  Future<PublicFeedPage> fetchPage({
    String? type,
    String? cursor,
    String mode = 'FOR_YOU',
    String? accessToken,
    int limit = 20,
  }) async {
    if (limit < 1 || limit > 50) {
      throw ArgumentError.value(limit, 'limit', 'Must be between 1 and 50.');
    }
    final selectedBase = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw const PublicFeedException('WINNA server is not connected yet.');
    }
    final normalizedBase = selectedBase.replaceFirst(RegExp(r'/+$'), '');
    final query = <String, String>{'mode': mode, 'limit': '$limit'};
    if (type != null && type.isNotEmpty) query['type'] = type;
    if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;

    final authenticated = mode == 'FOLLOWING' ||
        (mode == 'FOR_YOU' && accessToken != null && accessToken.isNotEmpty);
    final path = authenticated ? 'content/feed' : 'content/public/feed';
    final uri = Uri.parse('$normalizedBase/api/v1/$path')
        .replace(queryParameters: query);
    if (authenticated && (accessToken == null || accessToken.isEmpty)) {
      throw const PublicFeedException('Sign in is required to view Following videos.');
    }

    try {
      final response = await _client.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (authenticated) 'Authorization': 'Bearer $accessToken',
        },
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw PublicFeedException(
          'Feed request failed (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Feed response must be a JSON object.');
      }
      return PublicFeedPage.fromJson(decoded);
    } on PublicFeedException {
      rethrow;
    } on FormatException {
      throw const PublicFeedException('The server returned an invalid feed response.');
    } on Exception catch (error) {
      throw PublicFeedException('Unable to load public content: $error');
    }
  }


  /// Requests short-lived HLS access for a signed-in viewer or a public guest.
  /// The Cookie header is passed to the native player for playlist, segment and key requests.
  Future<WatchPlaybackAuthorization> createAuthorizedPlayback({
    required String contentId,
    String? accessToken,
  }) async {
    final selectedBase = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw const PublicFeedException('WINNA server is not connected yet.');
    }
    final normalizedBase = selectedBase.replaceFirst(RegExp(r'/+
    required String contentId,
    required String accessToken,
  }) async {
    if (accessToken.isEmpty) {
      throw const PublicFeedException('Sign in is required to download this video.');
    }
    final selectedBase = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw const PublicFeedException('WINNA server is not connected yet.');
    }
    var normalizedBase = selectedBase;
    while (normalizedBase.endsWith('/')) {
      normalizedBase = normalizedBase.substring(0, normalizedBase.length - 1);
    }
    final uri = Uri.parse(
      '$normalizedBase/api/v1/content/${Uri.encodeComponent(contentId)}/download',
    );
    try {
      final response = await _client.get(uri, headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $accessToken',
      }).timeout(const Duration(seconds: 15));
      if (response.statusCode == 403) {
        throw const PublicFeedException('The creator has disabled downloads.');
      }
      if (response.statusCode != 200) {
        throw PublicFeedException(
          'Could not authorize video download (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['url'] is! String ||
          (decoded['url'] as String).isEmpty) {
        throw const FormatException('Download response is missing its URL.');
      }
      final downloadUri = Uri.tryParse(decoded['url'] as String);
      if (downloadUri == null ||
          downloadUri.scheme != 'https' ||
          downloadUri.host.isEmpty) {
        throw const FormatException('Download URL must be a valid HTTPS URL.');
      }
      return downloadUri.toString();
    } on PublicFeedException {
      rethrow;
    } on FormatException {
      throw const PublicFeedException('The server returned an invalid download response.');
    } on Exception catch (error) {
      throw PublicFeedException('Could not authorize video download: $error');
    }
  }

  Future<void> recordWatchProgress({
    required String contentId,
    required String accessToken,
    required int watchedSeconds,
    bool completed = false,
  }) async {
    if (accessToken.isEmpty) return;
    final selectedBase = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw const PublicFeedException('WINNA server is not connected yet.');
    }
    var normalizedBase = selectedBase;
    while (normalizedBase.endsWith('/')) {
      normalizedBase = normalizedBase.substring(0, normalizedBase.length - 1);
    }
    final uri = Uri.parse(
      '$normalizedBase/api/v1/content/${Uri.encodeComponent(contentId)}/view',
    );
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode({
          'watchedSeconds': watchedSeconds.clamp(0, 86400),
          'completed': completed,
        }),
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw PublicFeedException(
          'Could not save watch progress (HTTP ${response.statusCode}).',
        );
      }
    } on PublicFeedException {
      rethrow;
    } on Exception catch (error) {
      throw PublicFeedException('Could not save watch progress: $error');
    }
  }

  void close() => _client.close();
}
), '');
    final authenticated = accessToken != null && accessToken.isNotEmpty;
    final suffix = authenticated ? 'playback' : 'playback/guest';
    final uri = Uri.parse(
      '$normalizedBase/api/v1/content/${Uri.encodeComponent(contentId)}/$suffix',
    );
    try {
      final response = await _client.get(uri, headers: {
        'Accept': 'application/json',
        if (authenticated) 'Authorization': 'Bearer $accessToken',
      }).timeout(const Duration(seconds: 15));
      if (response.statusCode == 403) {
        throw const PublicFeedException('You do not have permission to watch this video.');
      }
      if (response.statusCode != 200) {
        throw PublicFeedException(
          'Could not authorize video playback (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['playbackType'] != 'HLS' ||
          decoded['playlistUrl'] is! String ||
          (decoded['playlistUrl'] as String).isEmpty) {
        throw const FormatException('Playback response is missing its HLS playlist.');
      }
      final playlistUri = Uri.tryParse(decoded['playlistUrl'] as String);
      if (playlistUri == null ||
          playlistUri.scheme != 'https' ||
          playlistUri.host.isEmpty) {
        throw const FormatException('HLS playlist URL must use HTTPS.');
      }
      final cookieHeader = decoded['cookieHeader']?.toString().trim() ?? '';
      if (cookieHeader.isEmpty || cookieHeader.contains('\r') || cookieHeader.contains('\n')) {
        throw const FormatException('Playback response is missing valid signed cookies.');
      }
      final expiresAt = DateTime.tryParse(decoded['expiresAt']?.toString() ?? '');
      final expiresInSeconds = int.tryParse(decoded['expiresInSeconds']?.toString() ?? '') ?? 300;
      if (expiresInSeconds < 30 || expiresInSeconds > 86400) {
        throw const FormatException('Playback authorization lifetime is invalid.');
      }
      return WatchPlaybackAuthorization(
        url: playlistUri.toString(),
        headers: {'Cookie': cookieHeader},
        expiresAt: expiresAt,
        expiresInSeconds: expiresInSeconds,
      );
    } on PublicFeedException {
      rethrow;
    } on FormatException {
      throw const PublicFeedException('The server returned invalid playback credentials.');
    } on Exception catch (error) {
      throw PublicFeedException('Could not authorize video playback: $error');
    }
  }

  Future<String> createAuthorizedDownloadUrl({
    required String contentId,
    required String accessToken,
  }) async {
    if (accessToken.isEmpty) {
      throw const PublicFeedException('Sign in is required to download this video.');
    }
    final selectedBase = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw const PublicFeedException('WINNA server is not connected yet.');
    }
    var normalizedBase = selectedBase;
    while (normalizedBase.endsWith('/')) {
      normalizedBase = normalizedBase.substring(0, normalizedBase.length - 1);
    }
    final uri = Uri.parse(
      '$normalizedBase/api/v1/content/${Uri.encodeComponent(contentId)}/download',
    );
    try {
      final response = await _client.get(uri, headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $accessToken',
      }).timeout(const Duration(seconds: 15));
      if (response.statusCode == 403) {
        throw const PublicFeedException('The creator has disabled downloads.');
      }
      if (response.statusCode != 200) {
        throw PublicFeedException(
          'Could not authorize video download (HTTP ${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['url'] is! String ||
          (decoded['url'] as String).isEmpty) {
        throw const FormatException('Download response is missing its URL.');
      }
      final downloadUri = Uri.tryParse(decoded['url'] as String);
      if (downloadUri == null ||
          downloadUri.scheme != 'https' ||
          downloadUri.host.isEmpty) {
        throw const FormatException('Download URL must be a valid HTTPS URL.');
      }
      return downloadUri.toString();
    } on PublicFeedException {
      rethrow;
    } on FormatException {
      throw const PublicFeedException('The server returned an invalid download response.');
    } on Exception catch (error) {
      throw PublicFeedException('Could not authorize video download: $error');
    }
  }

  Future<void> recordWatchProgress({
    required String contentId,
    required String accessToken,
    required int watchedSeconds,
    bool completed = false,
  }) async {
    if (accessToken.isEmpty) return;
    final selectedBase = (_baseUrl ?? WinnaApiConfig.baseUrl).trim();
    if (selectedBase.isEmpty) {
      throw const PublicFeedException('WINNA server is not connected yet.');
    }
    var normalizedBase = selectedBase;
    while (normalizedBase.endsWith('/')) {
      normalizedBase = normalizedBase.substring(0, normalizedBase.length - 1);
    }
    final uri = Uri.parse(
      '$normalizedBase/api/v1/content/${Uri.encodeComponent(contentId)}/view',
    );
    try {
      final response = await _client.post(
        uri,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode({
          'watchedSeconds': watchedSeconds.clamp(0, 86400),
          'completed': completed,
        }),
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw PublicFeedException(
          'Could not save watch progress (HTTP ${response.statusCode}).',
        );
      }
    } on PublicFeedException {
      rethrow;
    } on Exception catch (error) {
      throw PublicFeedException('Could not save watch progress: $error');
    }
  }

  void close() => _client.close();
}
