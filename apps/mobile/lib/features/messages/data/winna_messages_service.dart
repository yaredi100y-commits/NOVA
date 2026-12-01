import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/network/winna_api_config.dart';
import '../../auth/data/winna_auth_service.dart';

class WinnaMessageException implements Exception {
  const WinnaMessageException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WinnaConversation {
  const WinnaConversation({required this.id, required this.title, required this.subtitle, required this.lastMessage, required this.updatedAt, required this.unreadCount});
  final String id, title, subtitle, lastMessage;
  final DateTime? updatedAt;
  final int unreadCount;

  factory WinnaConversation.fromJson(Map<String, dynamic> json) {
    final other = json['otherParticipant'] is Map ? Map<String, dynamic>.from(json['otherParticipant'] as Map) : <String, dynamic>{};
    final user = other['user'] is Map ? Map<String, dynamic>.from(other['user'] as Map) : <String, dynamic>{};
    final profile = user['profile'] is Map ? Map<String, dynamic>.from(user['profile'] as Map) : <String, dynamic>{};
    final name = profile['displayName']?.toString() ?? profile['username']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? '';
    final last = json['lastMessage'] is Map ? Map<String, dynamic>.from(json['lastMessage'] as Map) : <String, dynamic>{};
    return WinnaConversation(
      id: json['id']?.toString() ?? '',
      title: name,
      subtitle: username.isEmpty ? '' : '@$username',
      lastMessage: last['body']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? last['createdAt']?.toString() ?? ''),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class WinnaChatMessage {
  const WinnaChatMessage({required this.id, required this.body, required this.createdAt, required this.senderId});
  final String id, body, senderId;
  final DateTime? createdAt;
  factory WinnaChatMessage.fromJson(Map<String, dynamic> json) => WinnaChatMessage(
    id: json['id']?.toString() ?? '',
    body: json['body']?.toString() ?? '',
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    senderId: json['senderId']?.toString() ?? '',
  );
}

class WinnaMessagesService {
  WinnaMessagesService({http.Client? client, WinnaAuthService? auth}) : _client = client ?? http.Client(), _auth = auth ?? WinnaAuthService();
  final http.Client _client;
  final WinnaAuthService _auth;

  Uri _uri(String path) {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw const WinnaMessageException('WINNA server is not configured yet.');
    return Uri.parse('$base/api/v1/messages$path');
  }

  Future<dynamic> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw const WinnaMessageException('Please sign in to use WINNA Inbox.');
    final headers = <String, String>{'Accept':'application/json','Content-Type':'application/json','Authorization':'Bearer $token'};
    try {
      final uri = _uri(path);
      late http.Response response;
      if (method == 'GET') {
        response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      } else if (method == 'PATCH') {
        response = await _client.patch(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
      } else {
        response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
      }
      final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaMessageException(message is List ? message.join(', ') : message?.toString() ?? 'Messaging request failed (${response.statusCode}).');
      }
      return decoded;
    } on WinnaMessageException {
      rethrow;
    } on FormatException {
      throw const WinnaMessageException('The server returned unreadable messaging data.');
    } on Exception catch (error) {
      throw WinnaMessageException('Could not connect to WINNA messaging: $error');
    }
  }

  Future<List<WinnaConversation>> fetchConversations() async {
    final raw = await _request('GET', '/conversations');
    if (raw is! List) throw const WinnaMessageException('The server returned an invalid conversation list.');
    return raw.whereType<Map>().map((e) => WinnaConversation.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<String> startConversation(String username) async {
    final clean = username.trim().replaceFirst(RegExp(r'^@'), '');
    final data = await _request('POST', '/conversations', body: {'username': clean});
    final id = data is Map ? data['conversationId']?.toString() ?? data['id']?.toString() : null;
    if (id == null || id.isEmpty) throw const WinnaMessageException('The server did not return a conversation ID.');
    return id;
  }

  Future<List<WinnaChatMessage>> fetchMessages(String conversationId) async {
    final raw = await _request('GET', '/conversations/$conversationId');
    if (raw is! List) throw const WinnaMessageException('The server returned an invalid message list.');
    return raw.whereType<Map>().map((e) => WinnaChatMessage.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> sendMessage(String conversationId, String body) async {
    await _request('POST', '/conversations/$conversationId', body: {'body': body.trim()});
  }

  Future<void> markRead(String conversationId) async {
    await _request('PATCH', '/conversations/$conversationId/read');
  }

  void close() { _client.close(); _auth.close(); }
}
