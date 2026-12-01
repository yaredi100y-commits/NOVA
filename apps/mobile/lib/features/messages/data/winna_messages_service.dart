import 'dart:io';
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
  const WinnaConversation({required this.id, required this.title, required this.subtitle, required this.lastMessage, required this.updatedAt, required this.unreadCount, required this.isGroup, required this.memberCount});
  final String id, title, subtitle, lastMessage;
  final DateTime? updatedAt;
  final int unreadCount;
  final bool isGroup;
  final int memberCount;

  factory WinnaConversation.fromJson(Map<String, dynamic> json) {
    final other = json['otherParticipant'] is Map ? Map<String, dynamic>.from(json['otherParticipant'] as Map) : <String, dynamic>{};
    final user = other['user'] is Map ? Map<String, dynamic>.from(other['user'] as Map) : <String, dynamic>{};
    final profile = user['profile'] is Map ? Map<String, dynamic>.from(user['profile'] as Map) : <String, dynamic>{};
    final name = profile['displayName']?.toString() ?? profile['username']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? '';
    final last = json['lastMessage'] is Map ? Map<String, dynamic>.from(json['lastMessage'] as Map) : <String, dynamic>{};
    return WinnaConversation(
      id: json['id']?.toString() ?? '',
      title: json['type'] == 'GROUP' ? (json['title']?.toString() ?? 'Group chat') : name,
      subtitle: username.isEmpty ? '' : '@$username',
      lastMessage: last['body']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? last['createdAt']?.toString() ?? ''),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      isGroup: json['type'] == 'GROUP',
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 2,
    );
  }
}

class WinnaMessageAttachment {
  const WinnaMessageAttachment({required this.id, required this.kind, required this.fileName, required this.mimeType, required this.downloadUrl});
  final String id, kind, fileName, mimeType, downloadUrl;
  factory WinnaMessageAttachment.fromJson(Map<String, dynamic> json) => WinnaMessageAttachment(
    id: json['id']?.toString() ?? '', kind: json['kind']?.toString() ?? 'DOCUMENT',
    fileName: json['fileName']?.toString() ?? 'Attachment', mimeType: json['mimeType']?.toString() ?? 'application/octet-stream',
    downloadUrl: json['downloadUrl']?.toString() ?? '',
  );
}

class WinnaChatMessage {
  const WinnaChatMessage({required this.id, required this.body, required this.createdAt, required this.senderId, required this.attachments});
  final String id, body, senderId;
  final List<WinnaMessageAttachment> attachments;
  final DateTime? createdAt;
  factory WinnaChatMessage.fromJson(Map<String, dynamic> json) => WinnaChatMessage(
    id: json['id']?.toString() ?? '',
    body: json['body']?.toString() ?? '',
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    senderId: json['senderId']?.toString() ?? '',
    attachments: (json['attachments'] is List ? (json['attachments'] as List).whereType<Map>().map((e) => WinnaMessageAttachment.fromJson(Map<String,dynamic>.from(e))).toList() : const <WinnaMessageAttachment>[]),
  );
}

class WinnaMessagesService {
  WinnaMessagesService({http.Client? client, WinnaAuthService? auth}) : _client = client ?? http.Client(), _auth = auth ?? WinnaAuthService();
  final http.Client _client;
  final WinnaAuthService _auth;

  String get _base => WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+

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

  Future<String> createGroup(String title, List<String> usernames) async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw const WinnaMessageException('Please sign in to create a group.');
    final response = await _client.post(_uri('/groups'), headers: {'Authorization':'Bearer $token','Content-Type':'application/json','Accept':'application/json'}, body: jsonEncode({'title':title.trim(),'usernames':usernames}));
    final data = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300 || data is! Map) {
      final message = data is Map ? data['message'] : null;
      throw WinnaMessageException(message?.toString() ?? 'Could not create group.');
    }
    final id = data['conversationId']?.toString();
    if (id == null || id.isEmpty) throw const WinnaMessageException('The server did not return a group ID.');
    return id;
  }

  Future<String> uploadAttachment(File file, {required String fileName, required String mimeType}) async {
    final size = await file.length();
    if (size <= 0 || size > 20 * 1024 * 1024) throw const WinnaMessageException('Chat attachments must be between 1 byte and 20 MB.');
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw const WinnaMessageException('Please sign in to send attachments.');
    final init = await _client.post(_mediaUri('/uploads'), headers: {'Authorization':'Bearer $token','Content-Type':'application/json','Accept':'application/json'}, body: jsonEncode({'purpose':'CONTENT','mimeType':mimeType,'sizeBytes':size,'filename':fileName}));
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) throw WinnaMessageException('Could not prepare upload (${init.statusCode}).');
    final uploadUrl = initData['uploadUrl']?.toString();
    final asset = initData['asset'] is Map ? Map<String,dynamic>.from(initData['asset'] as Map) : <String,dynamic>{};
    final assetId = asset['id']?.toString();
    final requiredHeaders = initData['requiredHeaders'] is Map ? Map<String,dynamic>.from(initData['requiredHeaders'] as Map) : <String,dynamic>{};
    if (uploadUrl == null || assetId == null) throw const WinnaMessageException('The upload service returned incomplete details.');
    final put = await _client.put(Uri.parse(uploadUrl), headers: requiredHeaders.map((k,v)=>MapEntry(k,v.toString())), body: await file.readAsBytes());
    if (put.statusCode < 200 || put.statusCode >= 300) throw WinnaMessageException('File upload failed (${put.statusCode}).');
    final complete = await _client.post(_mediaUri('/uploads/$assetId/complete'), headers: {'Authorization':'Bearer $token','Accept':'application/json'});
    if (complete.statusCode < 200 || complete.statusCode >= 300) throw WinnaMessageException('Could not complete file upload (${complete.statusCode}).');
    for (var attempt=0; attempt<30; attempt++) {
      await Future<void>.delayed(const Duration(seconds:2));
      final status = await _client.get(_mediaUri('/$assetId'), headers: {'Authorization':'Bearer $token','Accept':'application/json'});
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') return assetId;
      if (value is Map && (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) throw const WinnaMessageException('This file did not pass WINNA media checks.');
    }
    throw const WinnaMessageException('File is still being checked. Please try sending it again shortly.');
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

  Future<void> sendMessage(String conversationId, String body, {List<String> attachmentAssetIds = const []}) async {
    await _request('POST', '/conversations/$conversationId', body: {'body': body.trim(), 'attachmentAssetIds': attachmentAssetIds});
  }

  Future<void> markRead(String conversationId) async {
    await _request('PATCH', '/conversations/$conversationId/read');
  }

  void close() { _client.close(); _auth.close(); }
}
), '');

  Uri _uri(String path) {
    if (_base.isEmpty) throw const WinnaMessageException('WINNA server is not configured yet.');
    return Uri.parse('$_base/api/v1/messages$path');
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) throw const WinnaMessageException('WINNA server is not configured yet.');
    return Uri.parse('$_base/api/v1/media$path');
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
