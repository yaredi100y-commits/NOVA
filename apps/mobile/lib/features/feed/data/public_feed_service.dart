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
    this.authorName,
    this.username,
    this.mediaUrl,
    this.thumbnailUrl,
    this.mimeType,
    this.durationSeconds,
  });

  final String id;
  final String type;
  final String? title;
  final String? body;
  final String? authorName;
  final String? username;
  final String? mediaUrl;
  final String? thumbnailUrl;
  final String? mimeType;
  final int? durationSeconds;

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
      authorName: profile['displayName']?.toString(),
      username: profile['username']?.toString(),
      mediaUrl: (media['mediaUrl'] ?? media['url'])?.toString(),
      thumbnailUrl: (media['thumbnailUrl'] ?? media['thumbnail_url'])?.toString(),
      mimeType: media['mimeType']?.toString(),
      durationSeconds: int.tryParse(media['durationSeconds']?.toString() ?? ''),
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
    final base = (_baseUrl ?? WinnaApiConfig.baseUrl).trim().replaceFirst(RegExp(r'/+
    try {
      final response = await _client
          .get(uri, headers: {
            'Accept': 'application/json',
            if (mode == 'FOLLOWING' && accessToken != null && accessToken.isNotEmpty)
              'Authorization': 'Bearer $accessToken',
          })
          .timeout(const Duration(seconds: 15));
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

  void close() => _client.close();
}
), '');
    if (base.isEmpty) throw const PublicFeedException('WINNA server is not connected yet.');
    final followingQuery = <String, String>{'mode': mode, 'limit': '$limit'};
    if (type != null && type.isNotEmpty) followingQuery['type'] = type;
    if (cursor != null && cursor.isNotEmpty) followingQuery['cursor'] = cursor;
    final uri = mode == 'FOLLOWING'
        ? Uri.parse('$base/api/v1/content/feed').replace(queryParameters: followingQuery)
        : WinnaApiConfig.publicFeedUri(
            type: type,
            cursor: cursor,
            mode: mode,
            limit: limit,
            overrideBaseUrl: _baseUrl,
          );
    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw PublicFeedException(
          'Public feed request failed (HTTP ${response.statusCode}).',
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

  void close() => _client.close();
}
