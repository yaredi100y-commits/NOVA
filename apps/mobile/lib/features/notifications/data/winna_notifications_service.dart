import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../../../core/network/winna_api_config.dart';

class WinnaNotification {
  const WinnaNotification({required this.id, required this.type, required this.title, required this.body, required this.createdAt, this.readAt, this.actorName, this.resourceType, this.resourceId});
  final String id, type, title, body;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? actorName, resourceType, resourceId;
  bool get isRead => readAt != null;
  factory WinnaNotification.fromJson(Map<String, dynamic> j) {
    final actor = j['actor'] is Map ? j['actor'] as Map : const {};
    final profile = actor['profile'] is Map ? actor['profile'] as Map : const {};
    return WinnaNotification(
      id: j['id']?.toString() ?? '', type: j['type']?.toString() ?? 'SYSTEM',
      title: j['title']?.toString() ?? 'WINNA notification', body: j['body']?.toString() ?? '',
      createdAt: DateTime.tryParse(j['createdAt']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      readAt: DateTime.tryParse(j['readAt']?.toString() ?? ''),
      actorName: profile['displayName']?.toString() ?? profile['username']?.toString(),
      resourceType: j['resourceType']?.toString(), resourceId: j['resourceId']?.toString(),
    );
  }
}

class WinnaNotificationsService {
  WinnaNotificationsService({http.Client? client, FlutterSecureStorage? storage}) : _client = client ?? http.Client(), _storage = storage ?? const FlutterSecureStorage();
  final http.Client _client;
  final FlutterSecureStorage _storage;
  Uri _uri(String path) {
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.isEmpty) throw StateError('WINNA server is not connected yet.');
    return Uri.parse('$base/api/v1/notifications$path');
  }
  Future<Map<String,String>> _headers() async {
    final token = await _storage.read(key: 'winna_access_token');
    if (token == null || token.isEmpty) throw StateError('Please sign in to view notifications.');
    return {'Accept':'application/json','Authorization':'Bearer $token'};
  }
  Future<List<WinnaNotification>> fetchNotifications() async {
    final r = await _client.get(_uri(''), headers: await _headers()).timeout(const Duration(seconds:15));
    if (r.statusCode < 200 || r.statusCode >= 300) throw StateError('Could not load notifications (HTTP ${r.statusCode}).');
    final data = jsonDecode(r.body);
    if (data is! List) throw const FormatException('Invalid notifications response.');
    return data.whereType<Map<String,dynamic>>().map(WinnaNotification.fromJson).toList();
  }
  Future<int> fetchUnreadCount() async {
    final r = await _client.get(_uri('/unread-count'), headers: await _headers()).timeout(const Duration(seconds:15));
    if (r.statusCode < 200 || r.statusCode >= 300) throw StateError('Could not load unread count.');
    final data = jsonDecode(r.body);
    return data is Map ? (data['unreadCount'] as num?)?.toInt() ?? 0 : 0;
  }
  Future<void> markRead(String id) async {
    final r = await _client.patch(_uri('/$id/read'), headers: await _headers()).timeout(const Duration(seconds:15));
    if (r.statusCode < 200 || r.statusCode >= 300) throw StateError('Could not mark notification as read.');
  }
  Future<void> markAllRead() async {
    final r = await _client.patch(_uri('/read-all'), headers: await _headers()).timeout(const Duration(seconds:15));
    if (r.statusCode < 200 || r.statusCode >= 300) throw StateError('Could not mark notifications as read.');
  }
  Future<Map<String, bool>> fetchPreferences() async {
    final r = await _client.get(_uri('/preferences'), headers: await _headers()).timeout(const Duration(seconds:15));
    if (r.statusCode < 200 || r.statusCode >= 300) throw StateError('Could not load notification preferences.');
    final data = jsonDecode(r.body);
    if (data is! Map) throw const FormatException('Invalid notification preferences response.');
    return {
      'pushSocial': data['pushSocial'] != false,
      'pushMessages': data['pushMessages'] != false,
      'pushSystem': data['pushSystem'] != false,
    };
  }
  Future<Map<String, bool>> updatePreferences(Map<String, bool> values) async {
    final r = await _client.patch(
      _uri('/preferences'),
      headers: {...await _headers(), 'Content-Type':'application/json'},
      body: jsonEncode(values),
    ).timeout(const Duration(seconds:15));
    if (r.statusCode < 200 || r.statusCode >= 300) throw StateError('Could not save notification preferences.');
    final data = jsonDecode(r.body);
    if (data is! Map) throw const FormatException('Invalid notification preferences response.');
    return {
      'pushSocial': data['pushSocial'] != false,
      'pushMessages': data['pushMessages'] != false,
      'pushSystem': data['pushSystem'] != false,
    };
  }
  void close() => _client.close();
}