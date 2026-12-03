import 'dart:convert';
import 'dart:io';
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
  const WinnaConversation({
    required this.id, required this.title, required this.subtitle,
    required this.lastMessage, required this.updatedAt, required this.unreadCount,
    required this.isGroup, required this.memberCount, required this.canManageGroup, required this.members,
    required this.membersCanSendMessages, required this.membersCanAddMembers,
  });
  final String id, title, subtitle, lastMessage;
  final DateTime? updatedAt;
  final int unreadCount, memberCount;
  final bool isGroup, canManageGroup, membersCanSendMessages, membersCanAddMembers;
  final List<Map<String, dynamic>> members;

  factory WinnaConversation.fromJson(Map<String, dynamic> json) {
    final other = json['otherParticipant'] is Map
        ? Map<String, dynamic>.from(json['otherParticipant'] as Map) : <String, dynamic>{};
    final user = other['user'] is Map
        ? Map<String, dynamic>.from(other['user'] as Map) : <String, dynamic>{};
    final profile = user['profile'] is Map
        ? Map<String, dynamic>.from(user['profile'] as Map) : <String, dynamic>{};
    final name = profile['displayName']?.toString() ?? profile['username']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? '';
    final last = json['lastMessage'] is Map
        ? Map<String, dynamic>.from(json['lastMessage'] as Map) : <String, dynamic>{};
    final group = json['type'] == 'GROUP';
    return WinnaConversation(
      id: json['id']?.toString() ?? '',
      title: group ? (json['title']?.toString() ?? 'Group chat') : name,
      subtitle: group ? ((json['memberCount']?.toString() ?? '') + ' members') : (username.isEmpty ? '' : '@' + username),
      lastMessage: last['body']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? last['createdAt']?.toString() ?? ''),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      isGroup: group,
      canManageGroup: json['canManageGroup'] == true,
      membersCanSendMessages: json['membersCanSendMessages'] != false,
      membersCanAddMembers: json['membersCanAddMembers'] == true,
      members: json['members'] is List ? (json['members'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [],
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 2,
    );
  }
}

class WinnaMessageAttachment {
  const WinnaMessageAttachment({
    required this.id, required this.kind, required this.fileName,
    required this.mimeType, required this.downloadUrl,
  });
  final String id, kind, fileName, mimeType, downloadUrl;
  factory WinnaMessageAttachment.fromJson(Map<String, dynamic> json) => WinnaMessageAttachment(
    id: json['id']?.toString() ?? '',
    kind: json['kind']?.toString() ?? 'DOCUMENT',
    fileName: json['fileName']?.toString() ?? 'Attachment',
    mimeType: json['mimeType']?.toString() ?? 'application/octet-stream',
    downloadUrl: json['downloadUrl']?.toString() ?? '',
  );
}

class WinnaChatMessage {
  const WinnaChatMessage({
    required this.id, required this.body, required this.createdAt,
    required this.senderId, required this.senderName, required this.attachments, required this.isMine,
    required this.receiptTotal, required this.deliveredCount, required this.readCount,
  });
  final String id, body, senderId, senderName;
  final DateTime? createdAt;
  final List<WinnaMessageAttachment> attachments;
  final bool isMine;
  final int receiptTotal, deliveredCount, readCount;
  String get receiptLabel {
    if (!isMine || receiptTotal == 0) return '';
    if (readCount == receiptTotal) return 'Read';
    if (deliveredCount == receiptTotal) return 'Delivered';
    if (deliveredCount > 0) return 'Delivered $deliveredCount/$receiptTotal';
    return 'Sent';
  }

  factory WinnaChatMessage.fromJson(Map<String, dynamic> json) {
    final sender = json['sender'] is Map
        ? Map<String, dynamic>.from(json['sender'] as Map) : <String, dynamic>{};
    final profile = sender['profile'] is Map
        ? Map<String, dynamic>.from(sender['profile'] as Map) : <String, dynamic>{};
    return WinnaChatMessage(
    id: json['id']?.toString() ?? '',
    body: json['body']?.toString() ?? '',
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
    senderId: json['senderId']?.toString() ?? '',
    senderName: profile['displayName']?.toString() ?? profile['username']?.toString() ?? 'WINNA user',
    isMine: json['isMine'] == true,
    receiptTotal: ((json['receiptSummary'] is Map ? (json['receiptSummary'] as Map)['total'] : 0) as num?)?.toInt() ?? 0,
    deliveredCount: ((json['receiptSummary'] is Map ? (json['receiptSummary'] as Map)['delivered'] : 0) as num?)?.toInt() ?? 0,
    readCount: ((json['receiptSummary'] is Map ? (json['receiptSummary'] as Map)['read'] : 0) as num?)?.toInt() ?? 0,
    attachments: json['attachments'] is List
        ? (json['attachments'] as List).whereType<Map>()
            .map((e) => WinnaMessageAttachment.fromJson(Map<String, dynamic>.from(e))).toList()
        : const <WinnaMessageAttachment>[],
    );
  }
}

class WinnaMessagesService {
  WinnaMessagesService({http.Client? client, WinnaAuthService? auth})
      : _client = client ?? http.Client(), _auth = auth ?? WinnaAuthService();
  final http.Client _client;
  final WinnaAuthService _auth;

  String get _base => WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  Uri _uri(String path) {
    if (_base.isEmpty) throw const WinnaMessageException('WINNA server is not configured yet.');
    return Uri.parse(_base + '/api/v1/messages' + path);
  }

  Uri _mediaUri(String path) {
    if (_base.isEmpty) throw const WinnaMessageException('WINNA server is not configured yet.');
    return Uri.parse(_base + '/api/v1/media' + path);
  }

  Future<String> _token() async {
    final token = await _auth.accessToken();
    if (token == null || token.isEmpty) throw const WinnaMessageException('Please sign in to use WINNA Inbox.');
    return token;
  }

  Future<Map<String, dynamic>> createAuthorizedAttachmentPlayback(String attachmentId) async {
    final token = await _token();
    final uri = _uri('/attachments/${Uri.encodeComponent(attachmentId)}/playback');
    try {
      final response = await _client.get(uri, headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 15));
      final decoded = response.body.isEmpty ? null : jsonDecode(response.body);
      if (response.statusCode == 403) {
        throw const WinnaMessageException('You cannot access this video attachment.');
      }
      if (response.statusCode != 200 || decoded is! Map) {
        throw WinnaMessageException('Could not authorize Inbox video (HTTP ${response.statusCode}).');
      }
      final playlist = Uri.tryParse(decoded['playlistUrl']?.toString() ?? '');
      final cookie = decoded['cookieHeader']?.toString().trim() ?? '';
      final lifetime = int.tryParse(decoded['expiresInSeconds']?.toString() ?? '') ?? 0;
      if (decoded['playbackType'] != 'HLS' || playlist == null ||
          playlist.scheme != 'https' || playlist.host.isEmpty ||
          cookie.isEmpty || cookie.contains('\\r') || cookie.contains('\\n') ||
          lifetime < 30 || lifetime > 86400) {
        throw const WinnaMessageException('The server returned invalid Inbox playback credentials.');
      }
      return {'url': playlist.toString(), 'headers': {'Cookie': cookie}};
    } on WinnaMessageException {
      rethrow;
    } on FormatException {
      throw const WinnaMessageException('The server returned invalid Inbox playback data.');
    } on Exception catch (error) {
      throw WinnaMessageException('Could not authorize Inbox video: $error');
    }
  }

  Future<dynamic> _request(String method, String path, {Map<String, dynamic>? body}) async {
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
        response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      } else if (method == 'PATCH') {
        response = await _client.patch(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
      } else {
        response = await _client.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20));
      }
      final decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? decoded['message'] : null;
        throw WinnaMessageException(message is List ? message.join(', ') : message?.toString() ?? 'Messaging request failed (' + response.statusCode.toString() + ').');
      }
      return decoded;
    } on WinnaMessageException {
      rethrow;
    } on FormatException {
      throw const WinnaMessageException('The server returned unreadable messaging data.');
    } on Exception catch (error) {
      throw WinnaMessageException('Could not connect to WINNA messaging: ' + error.toString());
    }
  }

  bool _closed = false;

  Stream<Map<String, dynamic>> messageEvents() async* {
    var retryDelay = 2;
    while (!_closed) {
      try {
        final token = await _token();
        final request = http.Request('GET', Uri.parse(_base + '/api/v1/notifications/stream'));
        request.headers.addAll({'Accept': 'text/event-stream', 'Cache-Control': 'no-cache', 'Authorization': 'Bearer ' + token});
        final response = await _client.send(request).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          await response.stream.drain<void>();
          throw WinnaMessageException('Live message connection failed (HTTP ${response.statusCode}).');
        }
        String eventType = 'message';
        final dataLines = <String>[];
        await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
          if (_closed) break;
          if (line.isEmpty) {
            if (dataLines.isNotEmpty) {
              final raw = dataLines.join('\\n');
              try {
                final decoded = jsonDecode(raw);
                if (decoded is Map) {
                  yield <String, dynamic>{'event': eventType, 'data': Map<String, dynamic>.from(decoded)};
                }
              } on FormatException {
                // Ignore malformed SSE frames and keep the connection alive.
              }
            }
            eventType = 'message';
            dataLines.clear();
          } else if (line.startsWith('event:')) {
            eventType = line.substring(6).trim();
          } else if (line.startsWith('data:')) {
            dataLines.add(line.substring(5).trimLeft());
          }
        }
        retryDelay = 2;
      } catch (_) {
        // Keep Inbox usable offline; reconnect below and retain HTTP polling as fallback.
      }
      if (!_closed) {
        await Future<void>.delayed(Duration(seconds: retryDelay));
        retryDelay = (retryDelay * 2).clamp(2, 30);
      }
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

  Future<String> createGroup(String title, List<String> usernames) async {
    final data = await _request('POST', '/groups', body: {'title': title.trim(), 'usernames': usernames});
    final id = data is Map ? data['conversationId']?.toString() : null;
    if (id == null || id.isEmpty) throw const WinnaMessageException('The server did not return a group ID.');
    return id;
  }

  Future<void> renameGroup(String conversationId, String title) async {
    await _request('PATCH', '/groups/' + conversationId, body: {'title': title.trim()});
  }

  Future<void> updateGroupSettings(
    String conversationId, {
    required bool membersCanSendMessages,
    required bool membersCanAddMembers,
  }) async {
    await _request('PATCH', '/groups/' + conversationId + '/settings', body: {
      'membersCanSendMessages': membersCanSendMessages,
      'membersCanAddMembers': membersCanAddMembers,
    });
  }

  Future<void> addGroupMembers(String conversationId, List<String> usernames) async {
    await _request('POST', '/groups/' + conversationId + '/members', body: {'usernames': usernames});
  }

  Future<void> removeGroupMember(String conversationId, String username) async {
    await _request('POST', '/groups/' + conversationId + '/members/remove', body: {'username': username});
  }

  Future<void> setGroupAdmin(String conversationId, String username, bool isAdmin) async {
    await _request('PATCH', '/groups/' + conversationId + '/admin', body: {'username': username, 'isAdmin': isAdmin});
  }

  Future<void> transferGroupAdmin(String conversationId, String username) async {
    await _request('POST', '/groups/' + conversationId + '/transfer-admin', body: {'username': username});
  }

  Future<void> leaveGroup(String conversationId) async {
    await _request('POST', '/groups/' + conversationId + '/leave');
  }

  Future<String> uploadAttachment(File file, {required String fileName, required String mimeType, void Function(double? progress, String stage)? onProgress}) async {
    final size = await file.length();
    if (size <= 0 || size > 20 * 1024 * 1024) {
      throw const WinnaMessageException('Chat attachments must be between 1 byte and 20 MB.');
    }
    onProgress?.call(0, 'Preparing upload…');
    final token = await _token();
    final init = await _client.post(
      _mediaUri('/uploads'),
      headers: {'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'purpose': 'CONTENT', 'mimeType': mimeType, 'sizeBytes': size, 'filename': fileName}),
    );
    final initData = jsonDecode(init.body);
    if (init.statusCode < 200 || init.statusCode >= 300 || initData is! Map) {
      throw WinnaMessageException('Could not prepare upload (' + init.statusCode.toString() + ').');
    }
    final uploadUrl = initData['uploadUrl']?.toString();
    final asset = initData['asset'] is Map ? Map<String, dynamic>.from(initData['asset'] as Map) : <String, dynamic>{};
    final assetId = asset['id']?.toString();
    final requiredHeaders = initData['requiredHeaders'] is Map
        ? Map<String, dynamic>.from(initData['requiredHeaders'] as Map) : <String, dynamic>{};
    if (uploadUrl == null || assetId == null) throw const WinnaMessageException('The upload service returned incomplete details.');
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
      throw WinnaMessageException('File upload failed (' + put.statusCode.toString() + ').');
    }
    onProgress?.call(null, 'Processing and checking attachment…');
    final complete = await _client.post(
      _mediaUri('/uploads/' + assetId + '/complete'),
      headers: {'Authorization': 'Bearer ' + token, 'Accept': 'application/json'},
    );
    if (complete.statusCode < 200 || complete.statusCode >= 300) {
      throw WinnaMessageException('Could not complete file upload (' + complete.statusCode.toString() + ').');
    }
    for (var attempt = 0; attempt < 240; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final status = await _client.get(_mediaUri('/' + assetId), headers: {'Authorization': 'Bearer ' + token, 'Accept': 'application/json'});
      if (status.statusCode != 200) continue;
      final value = jsonDecode(status.body);
      if (value is Map && value['status'] == 'READY') {
        onProgress?.call(1, 'Sending attachment…');
        return assetId;
      }
      if (value is Map && (value['status'] == 'REJECTED' || value['status'] == 'DELETED')) {
        throw const WinnaMessageException('This file did not pass WINNA media checks.');
      }
    }
    throw const WinnaMessageException('File is still being checked. Please try sending it again shortly.');
  }

  Future<List<WinnaChatMessage>> fetchMessages(String conversationId) async {
    final raw = await _request('GET', '/conversations/' + conversationId);
    if (raw is! List) throw const WinnaMessageException('The server returned an invalid message list.');
    return raw.whereType<Map>().map((e) => WinnaChatMessage.fromJson(Map<String, dynamic>.from(e))).toList();
  }


  Future<void> heartbeat() async {
    await _request('POST', '/presence/heartbeat');
  }

  Future<void> goOffline() async {
    await _request('POST', '/presence/offline');
  }

  Future<void> setTyping(String conversationId, bool isTyping) async {
    await _request('POST', '/conversations/' + conversationId + '/typing', body: {'isTyping': isTyping});
  }

  Future<Map<String, dynamic>> fetchPresence(String conversationId) async {
    final raw = await _request('GET', '/conversations/' + conversationId + '/presence');
    return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  }

  Future<void> sendMessage(String conversationId, String body, {List<String> attachmentAssetIds = const []}) async {
    final payload = <String, dynamic>{'attachmentAssetIds': attachmentAssetIds};
    if (body.trim().isNotEmpty) payload['body'] = body.trim();
    await _request('POST', '/conversations/' + conversationId, body: payload);
  }

  Future<void> markRead(String conversationId) async {
    await _request('PATCH', '/conversations/' + conversationId + '/read');
  }

  void close() {
    _closed = true;
    _client.close();
    _auth.close();
  }
}
