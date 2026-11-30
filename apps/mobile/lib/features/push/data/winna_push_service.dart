import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/winna_api_config.dart';

class WinnaPushService {
  WinnaPushService._();

  static const _apiKey = String.fromEnvironment('WINNA_FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('WINNA_FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('WINNA_FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('WINNA_FIREBASE_PROJECT_ID');
  static const _storageBucket = String.fromEnvironment('WINNA_FIREBASE_STORAGE_BUCKET');
  static const _storage = FlutterSecureStorage();
  static final _client = http.Client();
  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;
  static bool _ready = false;

  static bool get isReady => _ready;
  static Stream<RemoteMessage> get onMessageOpenedApp => FirebaseMessaging.onMessageOpenedApp;
  static Stream<RemoteMessage> get onForegroundMessage => FirebaseMessaging.onMessage;

  static Future<void> initialize() async {
    if (_apiKey.isEmpty || _appId.isEmpty || _senderId.isEmpty || _projectId.isEmpty) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseOptions(
          apiKey: _apiKey,
          appId: _appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
          storageBucket: _storageBucket.isEmpty ? null : _storageBucket,
        ));
      }
      _ready = true;
      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen((message) {
        // Foreground events are handled by the in-app notification centre.
      });
      _tokenSubscription ??= FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        unawaited(_sendToken(token));
      });
    } catch (_) {
      _ready = false;
    }
  }

  static Future<void> registerDevice() async {
    if (!_ready || !WinnaApiConfig.isConfigured) return;
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) await _sendToken(token);
  }

  static Future<void> _sendToken(String token) async {
    final accessToken = await _storage.read(key: 'winna_access_token');
    if (accessToken == null || accessToken.isEmpty || !WinnaApiConfig.isConfigured) return;
    final base = WinnaApiConfig.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final response = await _client.post(
      Uri.parse('$base/api/v1/notifications/devices'),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $accessToken',
      },
      body: jsonEncode({'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'}),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Could not register this device for push notifications.');
    }
  }

  static Future<void> dispose() async {
    await _tokenSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    _tokenSubscription = null;
    _foregroundSubscription = null;
    _client.close();
  }
}
