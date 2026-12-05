import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:file_picker/file_picker.dart';
import 'features/push/data/winna_push_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:gal/gal.dart';
import 'package:file_saver/file_saver.dart';
import 'package:http/http.dart' as http;
import 'package:winna_mobile/features/feed/presentation/winna_home_feed_actions.dart';
import 'package:winna_mobile/features/messages/presentation/winna_inbox_screen.dart';
import 'package:winna_mobile/features/messages/data/winna_messages_service.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:winna_mobile/core/network/winna_api_config.dart';
import 'package:winna_mobile/features/feed/data/public_feed_service.dart';
import 'package:winna_mobile/features/feed/data/watch_playback_progress_tracker.dart';
import 'package:winna_mobile/features/feed/presentation/winna_public_content_detail_screen.dart';
import 'package:winna_mobile/features/feed/presentation/winna_home_feed_video.dart';
import 'package:winna_mobile/features/auth/data/winna_auth_service.dart';
import 'package:winna_mobile/features/auth/presentation/winna_auth_screen.dart';
import 'package:winna_mobile/features/notifications/presentation/winna_notifications_screen.dart';
import 'package:winna_mobile/features/notifications/presentation/winna_notification_preferences_screen.dart';
import 'package:winna_mobile/features/content/presentation/winna_content_detail_screen.dart';
import 'package:winna_mobile/features/content/presentation/winna_video_upload_screen.dart';
import 'package:winna_mobile/features/content/presentation/winna_in_app_camera_screen.dart';
import 'package:winna_mobile/features/live/presentation/winna_live_hub_screen.dart';
import 'package:winna_mobile/features/live/data/winna_live_service.dart';
import 'package:winna_mobile/features/notifications/data/winna_notifications_service.dart';
import 'package:winna_mobile/features/profile/data/winna_profile_service.dart';
import 'package:winna_mobile/features/stories/presentation/winna_stories_widgets.dart';
import 'package:winna_mobile/features/profile/presentation/winna_edit_profile_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_settings_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_blocked_accounts_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_muted_accounts_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_content_playback_settings_screen.dart';
import 'package:winna_mobile/features/feed/data/winna_playback_preferences.dart';
import 'package:winna_mobile/features/profile/presentation/winna_privacy_settings_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_personal_details_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_account_verification_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_account_permissions_screen.dart';
import 'package:winna_mobile/features/security/presentation/winna_account_security_screen.dart';
import 'package:winna_mobile/features/wallet/presentation/winna_wallet_screen.dart';
import 'package:winna_mobile/features/advertising/presentation/winna_promote_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_playlist_detail_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_follow_list_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_add_friends_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_follow_requests_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_content_detail_screen.dart' as profile_detail;
import 'package:winna_mobile/features/profile/presentation/winna_public_profile_screen.dart';
import 'package:winna_mobile/features/profile/presentation/winna_saved_content_screen.dart';
import 'package:winna_mobile/l10n/app_localizations.dart';

const _panel = Color(0xFFF3F6FA);
const _blue = Color(0xFF20BFFF);

final RouteObserver<PageRoute<dynamic>> _appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.white,
    systemNavigationBarColor: Colors.white,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(const WinnaApp());
  // Firebase initialization must not delay the first Flutter frame or expose
  // the OS launch window for longer than necessary.
  unawaited(WinnaPushService.initialize());
}

class WinnaApp extends StatefulWidget {
  const WinnaApp({super.key});
  static const supportedLocales = <Locale>[
    Locale('en'), Locale('sw'), Locale('fr'), Locale('ar'), Locale('es')
  ];

  @override
  State<WinnaApp> createState() => _WinnaAppState();
}

class _WinnaAppState extends State<WinnaApp> {
  Locale _locale = const Locale('en');
  bool _showHome = false;

  void _changeLocale(Locale locale) {
    if (!WinnaApp.supportedLocales.contains(locale)) return;
    setState(() => _locale = locale);
  }

  void _finishSplash() {
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.white,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.dark,
    ));
    setState(() => _showHome = true);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => AppLocalizations.of(context).appName,
    debugShowCheckedModeBanner: false,
    navigatorObservers: [_appRouteObserver],
    locale: _locale,
    supportedLocales: WinnaApp.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(seedColor: _blue, brightness: Brightness.light),
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Color(0xFF111827), elevation: 0),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        indicatorColor: Color(0x2220BFFF),
        labelTextStyle: WidgetStatePropertyAll(TextStyle(color: Color(0xFF111827), fontWeight: FontWeight.w600)),
        iconTheme: WidgetStatePropertyAll(IconThemeData(color: Color(0xFF4B5563))),
      ),
      cardTheme: const CardThemeData(color: Color(0xFFF3F6FA), surfaceTintColor: Colors.transparent, elevation: 0),
      useMaterial3: true,
    ),
    home: _showHome
        ? _WinnaHomeScreen(locale: _locale, onLocaleChanged: _changeLocale)
        : const _WinnaSplashScreen(),
  );
}

class _WinnaSplashScreen extends StatefulWidget {
  const _WinnaSplashScreen();

  @override
  State<_WinnaSplashScreen> createState() => _WinnaSplashScreenState();
}

class _WinnaSplashScreenState extends State<_WinnaSplashScreen>
    with SingleTickerProviderStateMixin {
  Timer? _timer;
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat();

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        context.findAncestorStateOfType<_WinnaAppState>()?._finishSplash();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SizedBox.expand(
      child: Center(
        child: AnimatedBuilder(
          animation: _pulseController,
          builder: (context, child) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: 0.985 + (_pulseController.value *
                    (1 - _pulseController.value) * 0.06),
                child: SizedBox(
                width: 154,
                height: 154,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(154, 154),
                      painter: _WinnaPulsePainter(_pulseController.value),
                    ),
                    Transform.rotate(
                      angle: _pulseController.value * 6.283185307179586,
                      child: const Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: EdgeInsets.only(top: 5),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0xFF8B5CF6),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x558B5CF6),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: SizedBox(width: 9, height: 9),
                          ),
                        ),
                      ),
                    ),
                    const Text(
                      'WINNA',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF1677FF),
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.8,
                      ),
                    ),
                  ],
                ),
                ),
              ),
              const SizedBox(height: 3),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 850),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - value)),
                    child: child,
                  ),
                ),
                child: const Text(
                  'CONNECT  •  CREATE  •  DISCOVER',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WinnaPulsePainter extends CustomPainter {
  const _WinnaPulsePainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 13;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0x2220BFFF).withValues(
            alpha: 0.10 + (progress * (1 - progress) * 0.42),
          ),
          const Color(0x0020BFFF),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 0.92));
    canvas.drawCircle(center, radius * 0.92, glow);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x1420BFFF);
    canvas.drawCircle(center, radius, track);

    final sweep = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [
          Color(0x0020BFFF),
          Color(0xFF20BFFF),
          Color(0xFF8B5CF6),
        ],
        stops: [0, 0.58, 1],
      ).createShader(rect);
    canvas.drawArc(
      rect,
      -1.5707963267948966 + progress * 6.283185307179586,
      1.9,
      false,
      sweep,
    );
  }

  @override
  bool shouldRepaint(covariant _WinnaPulsePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _WinnaHomeScreen extends StatefulWidget {
  const _WinnaHomeScreen({required this.locale, required this.onLocaleChanged});

  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<_WinnaHomeScreen> createState() => _WinnaHomeScreenState();
}

class _WinnaHomeScreenState extends State<_WinnaHomeScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  int _unreadNotificationCount = 0;
  Timer? _notificationRefreshTimer;
  Timer? _presenceHeartbeatTimer;
  Timer? _presencePollingTimer;
  DateTime? _lastPresenceTokenRefresh;
  StreamSubscription<RemoteMessage>? _foregroundPushSubscription;
  StreamSubscription<RemoteMessage>? _openedPushSubscription;
  final WinnaAuthService _authService = WinnaAuthService();
  final WinnaNotificationsService _notificationsService = WinnaNotificationsService();
  final WinnaMessagesService _realtimeService = WinnaMessagesService();
  StreamSubscription<Map<String, dynamic>>? _realtimeSubscription;
  int _profileRefreshKey = 0;
  int _presenceRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncPresenceHeartbeat();
    _startPresencePolling();
    _refreshUnreadNotificationCount();
    _startRealtimeEvents();
    _registerPushIfReady();
    if (WinnaPushService.isReady) {
      _openedPushSubscription = WinnaPushService.onMessageOpenedApp.listen(_handlePushOpened);
      _foregroundPushSubscription = WinnaPushService.onForegroundMessage.listen((message) {
        _refreshUnreadNotificationCount();
        if (!mounted) return;
        final title = message.notification?.title ?? 'New WINNA notification';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(title)));
      });
      _handleInitialPush();
    }
    _notificationRefreshTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => _refreshUnreadNotificationCount(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncPresenceHeartbeat();
      _startPresencePolling();
      _startRealtimeEvents();
    } else {
      // Explicitly publish offline when lifecycle callbacks are available.
      // The 90-second server expiry remains the fallback for abrupt termination.
      unawaited(_realtimeService.goOffline().catchError((_) {}));
      _presenceHeartbeatTimer?.cancel();
      _presenceHeartbeatTimer = null;
      _presencePollingTimer?.cancel();
      _presencePollingTimer = null;
    }
  }

  void _startPresencePolling() {
    _presencePollingTimer?.cancel();
    if (!WinnaApiConfig.isConfigured) return;
    _presencePollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      // Polling fallback keeps the profile presence snapshot fresh if SSE drops.
      setState(() { _profileRefreshKey++; _presenceRevision++; });
    });
  }

  Future<void> _syncPresenceHeartbeat() async {
    _presenceHeartbeatTimer?.cancel();
    _presenceHeartbeatTimer = null;
    if (!WinnaApiConfig.isConfigured) return;
    try {
      if (!await _authService.hasSession()) return;
      _lastPresenceTokenRefresh = DateTime.now();
      await _realtimeService.heartbeat();
      _presenceHeartbeatTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) async {
          if (!mounted) return;
          try {
            final lastRefresh = _lastPresenceTokenRefresh;
            if (lastRefresh == null ||
                DateTime.now().difference(lastRefresh) >= const Duration(minutes: 10)) {
              if (!await _authService.hasSession()) {
                _presenceHeartbeatTimer?.cancel();
                _presenceHeartbeatTimer = null;
                return;
              }
              _lastPresenceTokenRefresh = DateTime.now();
            }
            await _realtimeService.heartbeat();
          } catch (_) {
            // Presence naturally expires on the server if connectivity is lost.
          }
        },
      );
    } catch (_) {
      // Presence is best-effort and must never block normal app use.
    }
  }

  Future<void> _startRealtimeEvents() async {
    if (!WinnaApiConfig.isConfigured) return;
    try {
      if (!await _authService.hasSession()) return;
      await _realtimeSubscription?.cancel();
      _realtimeSubscription = _realtimeService.messageEvents().listen((event) {
        final type = event['event']?.toString();
        if (type == 'presence') {
          if (mounted) setState(() => _profileRefreshKey++);
        }
        if (type == 'notification' || type == 'notification_read' ||
            type == 'notifications_read_all' || type == 'message') {
          _refreshUnreadNotificationCount();
        }
      }, onError: (_) {
        // The 45-second unread-count refresh remains the fallback.
      });
    } catch (_) {
      // Guests and offline users continue to use the app normally.
    }
  }

  Future<void> _registerPushIfReady() async {
    if (!WinnaApiConfig.isConfigured || !WinnaPushService.isReady) return;
    try {
      if (await _authService.hasSession()) await WinnaPushService.registerDevice();
    } catch (_) {
      // Push registration can retry on the next authenticated app launch.
    }
  }

  Future<void> _handleInitialPush() async {
    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (message != null) _handlePushOpened(message);
    } catch (_) {
      // A missing or expired Firebase session must not interrupt app startup.
    }
  }

  Future<void> _handlePushOpened(RemoteMessage message) async {
    if (!mounted) return;
    var authenticated = false;
    try { authenticated = await _authService.hasSession(); } catch (_) {}
    if (!mounted) return;
    if (!authenticated) {
      await _openAccount();
      if (!mounted) return;
      try { authenticated = await _authService.hasSession(); } catch (_) {}
      if (!authenticated) return;
    }

    final notificationId = message.data['notificationId']?.toString();
    if (notificationId != null && notificationId.isNotEmpty) {
      try { await _notificationsService.markRead(notificationId); } catch (_) {}
    }

    final resourceType = message.data['resourceType']?.toString().toUpperCase();
    final notificationType = (message.data['notificationType'] ??
        message.data['type'] ?? '').toString().toUpperCase();
    final resourceId = message.data['resourceId']?.toString();
    if (resourceId == null || resourceId.isEmpty) {
      await _openInbox(initialTab: 1);
      return;
    }

    if (resourceType == 'COMMENT') {
      final profileService = WinnaProfileService();
      try {
        final target = await profileService.fetchCommentContext(resourceId);
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => profile_detail.WinnaContentDetailScreen(
            profileService: profileService,
            contentId: target['contentId'].toString(),
            onRequireAuth: _ensureSignedIn,
            openCommentsOnLoad: true,
            focusCommentId: target['rootCommentId']?.toString(),
          ),
        ));
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('This comment is unavailable: $error')),
          );
        }
      } finally {
        profileService.close();
      }
      return;
    }

    if (resourceType == 'CONTENT') {
      if (notificationType == 'COMMENT' || notificationType == 'REPLY' ||
          notificationType == 'COMMENT_REACTION') {
        final profileService = WinnaProfileService();
        try {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => profile_detail.WinnaContentDetailScreen(
              profileService: profileService,
              contentId: resourceId,
              onRequireAuth: _ensureSignedIn,
              openCommentsOnLoad: true,
            ),
          ));
        } finally {
          profileService.close();
        }
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => WinnaContentDetailScreen(contentId: resourceId),
        ));
      }
      return;
    }

    if (resourceType == 'MESSAGE') {
      await _openInbox(initialTab: 0, initialConversationId: resourceId);
      return;
    }

    if (resourceType == 'FOLLOW_REQUEST' || resourceType == 'FOLLOW-REQUEST') {
      await _openFollowRequestsFromInbox();
      return;
    }

    await _openInbox(initialTab: 1);
  }

  Future<void> _refreshUnreadNotificationCount() async {
    if (!WinnaApiConfig.isConfigured) return;
    try {
      if (!await _authService.hasSession()) {
        if (mounted && _unreadNotificationCount != 0) {
          setState(() => _unreadNotificationCount = 0);
        }
        return;
      }

      // The Home Inbox badge includes unread social/system notifications
      // and unread private/group messages.
      var notificationCount = _unreadNotificationCount;
      var messageCount = 0;
      try {
        notificationCount = await _notificationsService.fetchUnreadCount();
      } catch (_) {
        // Preserve the last known notification count during a temporary outage.
      }
      try {
        final conversations = await _realtimeService.fetchConversations();
        messageCount = conversations.fold<int>(
          0,
          (total, conversation) => total + conversation.unreadCount,
        );
      } catch (_) {
        // A message-list outage must not hide the notification count.
      }
      final total = notificationCount + messageCount;
      if (mounted) setState(() => _unreadNotificationCount = total);
    } catch (_) {
      // Keep the last known count when the server is temporarily unavailable.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceHeartbeatTimer?.cancel();
    _presencePollingTimer?.cancel();
    _notificationRefreshTimer?.cancel();
    _foregroundPushSubscription?.cancel();
    _openedPushSubscription?.cancel();
    _realtimeSubscription?.cancel();
    _realtimeService.close();
    _authService.close();
    _notificationsService.close();
    super.dispose();
  }

  Future<void> _handleAddStory() async {
    var authenticated = false;
    try {
      authenticated = await _authService.hasSession();
    } catch (_) {}
    if (!mounted) return;
    if (!authenticated) {
      await _openAccount();
      return;
    }
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const WinnaStoryComposerScreen()),
    );
    if (published == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your Story has been published.')),
      );
    }
  }

  Future<void> _handleCreatePost() async {
    final authenticated = await _ensureSignedIn();
    if (!mounted || !authenticated) return;
    final selectedMedia = await Navigator.of(context).push<PlatformFile>(
      MaterialPageRoute<PlatformFile>(
        builder: (_) => const WinnaInAppCameraScreen(),
      ),
    );
    if (!mounted || selectedMedia == null) return;
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => WinnaVideoUploadScreen(initialFile: selectedMedia),
      ),
    );
    if (published == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your post has been published.')),
      );
    }
  }

  Future<bool> _ensureSignedIn() async {
    try {
      if (await _authService.hasSession()) return true;
    } catch (_) {}
    await _openAccount();
    try {
      return await _authService.hasSession();
    } catch (_) {
      return false;
    }
  }

  Future<void> _openAccount() async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => const WinnaAuthScreen(),
    ));
    if (result == true && mounted) {
      setState(() => _profileRefreshKey++);
      await _registerPushIfReady();
      await _syncPresenceHeartbeat();
      await _startRealtimeEvents();
      await _refreshUnreadNotificationCount();
    }
  }

  void _profileSessionChanged() {
    if (mounted) setState(() => _profileRefreshKey++);
    _syncPresenceHeartbeat();
    _startRealtimeEvents();
    _refreshUnreadNotificationCount();
  }

  Future<void> _openFollowRequestsFromInbox() async {
    final service = WinnaProfileService();
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WinnaFollowRequestsScreen(profileService: service),
      ));
    } finally {
      service.close();
      if (mounted) _refreshUnreadNotificationCount();
    }
  }

  Future<void> _openInbox({int initialTab = 0, String? initialConversationId}) async {
    var authenticated = false;
    if (WinnaApiConfig.isConfigured) {
      try {
        authenticated = await _authService.hasSession();
      } catch (_) {
        authenticated = false;
      }
    }
    if (!mounted) return;
    if (!authenticated) {
      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(builder: (_) => const WinnaAuthScreen()),
      );
      authenticated = result == true;
    }
    if (!mounted || !authenticated) return;
    await _registerPushIfReady();
    await _startRealtimeEvents();
    await _refreshUnreadNotificationCount();
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _WinnaInboxHubScreen(initialTab: initialTab, initialConversationId: initialConversationId, onOpenFollowRequests: _openFollowRequestsFromInbox, onRequireAuth: _ensureSignedIn),
    ));
  }

  Future<void> _openHomeSearch() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Search'), centerTitle: false),
        body: _DiscoverTab(
          onRequireAuth: _ensureSignedIn,
          presenceRevision: _presenceRevision,
          searchOnly: true,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = <Widget>[
      _HomeTab(onOpenInbox: _openInbox, onAddStory: _handleAddStory, onRequireAuth: _ensureSignedIn, isVisible: _selectedIndex == 0, presenceRevision: _presenceRevision),
      _DiscoverTab(onRequireAuth: _ensureSignedIn, presenceRevision: _presenceRevision),
      _WatchTab(isVisible: _selectedIndex == 2, ensureSignedIn: _ensureSignedIn, presenceRevision: _presenceRevision),
      _ListenTab(isVisible: _selectedIndex == 3),
      _ProfileTab(key: ValueKey(_profileRefreshKey), locale: widget.locale, onLocaleChanged: widget.onLocaleChanged, onOpenAccount: _openAccount, authService: _authService, onSessionChanged: _profileSessionChanged, onRequireAuth: _ensureSignedIn),
    ];

    return Scaffold(
      appBar: _selectedIndex == 0
          ? AppBar(
              automaticallyImplyLeading: false,
              title: const SizedBox.shrink(),
              actions: [
                IconButton(
                  key: const ValueKey('open_home_search'),
                  tooltip: 'Search content',
                  onPressed: _openHomeSearch,
                  icon: const Icon(Icons.search_rounded, size: 27, color: _blue),
                ),
                IconButton(
                  key: const ValueKey('open_inbox'),
                  tooltip: 'Inbox and notifications',
                  onPressed: () => _openInbox(),
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.forum_rounded, size: 27, color: _blue),
                      if (_unreadNotificationCount > 0)
                        Positioned(
                          right: -7,
                          top: -6,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: const BoxDecoration(
                              color: Color(0xFFE53935),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _unreadNotificationCount > 99 ? '99+' : '$_unreadNotificationCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  key: const ValueKey('create_home_post'),
                  tooltip: 'Create a post',
                  onPressed: _handleCreatePost,
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _blue,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      size: 25,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            )
          : null,
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: _selectedIndex == 2
          ? null
          : NavigationBar(
              key: const ValueKey('main_bottom_navigation'),
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) => setState(() => _selectedIndex = index),
              backgroundColor: Colors.white,
              indicatorColor: _blue.withValues(alpha: 0.16),
              destinations: [
                NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: l10n.appName),
                NavigationDestination(icon: const Icon(Icons.explore_outlined), selectedIcon: const Icon(Icons.explore), label: l10n.discover),
                NavigationDestination(icon: const Icon(Icons.play_circle_outline), selectedIcon: const Icon(Icons.play_circle), label: l10n.watch),
                NavigationDestination(icon: const Icon(Icons.headphones_outlined), selectedIcon: const Icon(Icons.headphones), label: l10n.listen),
                NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: l10n.profile),
              ],
            ),
    );
  }
}


class _WinnaFeedCreatorAvatar extends StatefulWidget {
  const _WinnaFeedCreatorAvatar({
    required this.imageUrl,
    required this.isLive,
    required this.isOnline,
    required this.radius,
  });

  final String imageUrl;
  final bool isLive;
  final bool isOnline;
  final double radius;

  @override
  State<_WinnaFeedCreatorAvatar> createState() => _WinnaFeedCreatorAvatarState();
}

class _WinnaFeedCreatorAvatarState extends State<_WinnaFeedCreatorAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation;

  @override
  void initState() {
    super.initState();
    _rotation = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
    if (widget.isLive) _rotation.repeat();
  }

  @override
  void didUpdateWidget(covariant _WinnaFeedCreatorAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLive && !oldWidget.isLive) {
      _rotation.repeat();
    } else if (!widget.isLive && oldWidget.isLive) {
      _rotation.stop();
      _rotation.value = 0;
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: widget.radius - (widget.isLive ? 3 : 0),
      backgroundColor: const Color(0xFFE7F6FD),
      backgroundImage: widget.imageUrl.trim().isNotEmpty ? NetworkImage(widget.imageUrl) : null,
      child: widget.imageUrl.trim().isEmpty
          ? const Icon(Icons.person_outline, color: _blue, size: 20)
          : null,
    );
    final liveAvatar = widget.isLive
        ? AnimatedBuilder(
            animation: _rotation,
            builder: (context, child) => Transform.rotate(
              angle: _rotation.value * 6.283185307179586,
              child: Container(
                width: widget.radius * 2,
                height: widget.radius * 2,
                padding: const EdgeInsets.all(2.5),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(colors: [Color(0xFF20BFFF), Color(0xFF8B5CF6), Color(0xFF20BFFF)]),
                ),
                child: Transform.rotate(
                  angle: -_rotation.value * 6.283185307179586,
                  child: CircleAvatar(backgroundColor: Colors.white, child: avatar),
                ),
              ),
            ),
          )
        : avatar;
    if (!widget.isOnline) return liveAvatar;
    return Stack(clipBehavior: Clip.none, children: [
      liveAvatar,
      Positioned(right: -1, bottom: -1, child: Container(
        width: 11, height: 11,
        decoration: BoxDecoration(color: const Color(0xFF22C55E), shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2)),
      )),
    ]);
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab({required this.onOpenInbox, required this.onAddStory, required this.onRequireAuth, required this.isVisible, required this.presenceRevision});
  final int presenceRevision;
  final VoidCallback onOpenInbox;
  final Future<void> Function() onAddStory;
  final Future<bool> Function() onRequireAuth;
  final bool isVisible;

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  late final PublicFeedService _feedService;
  final ScrollController _scrollController = ScrollController();
  final List<PublicContentItem> _feedItems = [];
  String? _nextCursor;
  Object? _feedError;
  bool _isLoadingInitial = false;
  bool _isLoadingMore = false;
  bool _hasLoaded = false;
  static const _guestViewsKey = 'winna_guest_home_viewed_ids_v1';
  static const _guestViewLimit = 20;
  static const FlutterSecureStorage _guestViewStorage = FlutterSecureStorage();
  final Set<String> _guestViewedIds = <String>{};
  bool _guestViewsReady = false;
  bool _guestGatePending = false;
  Future<void> _guestViewQueue = Future<void>.value();

  @override
  void didUpdateWidget(covariant _HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presenceRevision != widget.presenceRevision && _hasLoaded) {
      unawaited(_refreshPresenceSnapshot());
    }
  }

  Future<void> _refreshPresenceSnapshot() async {
    if (!WinnaApiConfig.isConfigured || _feedItems.isEmpty) return;
    try {
      final page = await _feedService.fetchPage(limit: 20);
      if (!mounted) return;
      final refreshed = {for (final item in page.items) item.id: item};
      setState(() {
        for (var i = 0; i < _feedItems.length; i++) {
          final latest = refreshed[_feedItems[i].id];
          if (latest != null) _feedItems[i] = _feedItems[i].copyWithPresence(
            isLive: latest.isLive, isOnline: latest.isOnline);
        }
      });
    } catch (_) { /* Keep the last known presence snapshot. */ }
  }

  @override
  void initState() {
    super.initState();
    _feedService = PublicFeedService();
    _scrollController.addListener(_handleFeedScroll);
    unawaited(_initializeGuestViews());
  }

  Future<void> _initializeGuestViews() async {
    try {
      final stored = await _guestViewStorage.read(key: _guestViewsKey);
      if (stored != null && stored.isNotEmpty) {
        final decoded = jsonDecode(stored);
        if (decoded is List) {
          _guestViewedIds.addAll(decoded.map((value) => value.toString()).where((id) => id.isNotEmpty));
        }
      }
    } catch (_) {
      // If secure storage is unavailable, the in-memory limit still applies.
    }
    if (!mounted) return;
    setState(() => _guestViewsReady = true);
    if (WinnaApiConfig.isConfigured) _loadFirstPage();
  }

  Future<void> _recordGuestHomeView(String contentId) {
    // Serialize view events so simultaneous visible cards cannot exceed the
    // guest quota or overwrite a newer secure-storage snapshot.
    final operation = _guestViewQueue.then((_) => _recordGuestHomeViewSerial(contentId));
    _guestViewQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _recordGuestHomeViewSerial(String contentId) async {
    if (!_guestViewsReady || contentId.isEmpty || _guestGatePending || _guestViewedIds.contains(contentId)) return;
    var authenticated = false;
    final authService = WinnaAuthService();
    try { authenticated = await authService.hasSession(); } catch (_) {}
    finally { authService.close(); }
    if (!mounted || authenticated || _guestViewedIds.contains(contentId)) return;
    if (_guestViewedIds.length >= _guestViewLimit) {
      _guestGatePending = true;
      try { await widget.onRequireAuth(); } finally {
        if (mounted) _guestGatePending = false;
      }
      return;
    }
    _guestViewedIds.add(contentId);
    try {
      await _guestViewStorage.write(key: _guestViewsKey, value: jsonEncode(_guestViewedIds.toList()));
    } catch (_) {
      // Keep the current-session count if secure storage is unavailable.
    }
  }

  void _handleFeedScroll() {
    if (!_scrollController.hasClients || _isLoadingInitial || _isLoadingMore) return;
    if (_nextCursor != null && _scrollController.position.extentAfter < 500) {
      _loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleFeedScroll);
    _scrollController.dispose();
    _feedService.close();
    super.dispose();
  }

  Future<void> _loadFirstPage() async {
    if (!WinnaApiConfig.isConfigured || _isLoadingInitial) return;
    setState(() {
      _isLoadingInitial = true;
      _feedError = null;
    });
    try {
      final page = await _feedService.fetchPage(limit: 20);
      if (!mounted) return;
      setState(() {
        _feedItems
          ..clear()
          ..addAll(page.items);
        _nextCursor = page.nextCursor;
        _hasLoaded = true;
      });
    } catch (error) {
      if (mounted) setState(() { _feedError = error; _hasLoaded = true; });
    } finally {
      if (mounted) setState(() => _isLoadingInitial = false);
    }
  }

  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (!WinnaApiConfig.isConfigured || cursor == null || _isLoadingMore || _isLoadingInitial) return;
    setState(() { _isLoadingMore = true; _feedError = null; });
    try {
      final page = await _feedService.fetchPage(cursor: cursor, limit: 20);
      if (!mounted) return;
      final knownIds = _feedItems.map((item) => item.id).toSet();
      setState(() {
        _feedItems.addAll(page.items.where((item) => !knownIds.contains(item.id)));
        _nextCursor = page.nextCursor;
      });
    } catch (error) {
      if (mounted) setState(() => _feedError = error);
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _reloadFeed() async {
    await _loadFirstPage();
  }

  Widget _buildPublicFeed(BuildContext context) {
    if (!WinnaApiConfig.isConfigured) {
      return const Card(
        key: ValueKey('guest_feed_not_configured'),
        color: _panel,
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.cloud_off_outlined, color: _blue),
              SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Public feed is ready to connect', style: TextStyle(fontWeight: FontWeight.bold)),
                  SizedBox(height: 5),
                  Text('Guest browsing is supported. Public posts will load here after the WINNA server is deployed and its address is configured.',
                    style: TextStyle(color: Colors.black54)),
                ],
              )),
            ],
          ),
        ),
      );
    }

    if (_isLoadingInitial && !_hasLoaded) {
      return const Card(color: _panel, child: Padding(
        padding: EdgeInsets.all(22),
        child: Center(child: CircularProgressIndicator()),
      ));
    }
    if (_feedError != null && _feedItems.isEmpty) {
      return Card(color: _panel, child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Could not load public posts', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Check your connection and try again.', style: TextStyle(color: Colors.black54)),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: _loadFirstPage,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          )),
        ]),
      ));
    }
    if (_feedItems.isEmpty) {
      return const Card(color: _panel, child: Padding(
        padding: EdgeInsets.all(18),
        child: Text('No public posts yet. Check back later.', style: TextStyle(color: Colors.black54)),
      ));
    }
    return Column(children: [
      ..._feedItems.map((item) => _GuestViewTrackedPostCard(
        key: ValueKey('guest_view_${item.id}'),
        itemId: item.id,
        scrollController: _scrollController,
        enabled: widget.isVisible,
        onViewed: _recordGuestHomeView,
        child: _PublicPostCard(item: item, scrollController: _scrollController, isVisible: widget.isVisible, onRequireAuth: widget.onRequireAuth),
      )),
      if (_isLoadingMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
        )
      else if (_feedError != null)
        Align(
          alignment: Alignment.center,
          child: TextButton.icon(
            onPressed: _loadMore,
            icon: const Icon(Icons.refresh),
            label: const Text('Could not load more. Try again'),
          ),
        )
      else if (_nextCursor == null)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text("You're all caught up.", style: TextStyle(color: Colors.black54, fontSize: 12)),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: TextButton(onPressed: _loadMore, child: const Text('Load more')),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _reloadFeed,
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Text(l10n.welcome,
              style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('Your world. Your interests. All in one place.',
              style: theme.textTheme.bodyLarge?.copyWith(color: Colors.black54)),
            const SizedBox(height: 22),
            WinnaStoriesStrip(onAddStory: widget.onAddStory),
            const SizedBox(height: 24),
            Text('Explore WINNA',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.22,
              children: [
                const _HomeFeatureCard(icon: Icons.explore_outlined, title: 'Discover', subtitle: 'Find something new'),
                const _HomeFeatureCard(icon: Icons.play_circle_outline, title: 'Watch', subtitle: 'Videos and moments'),
                const _HomeFeatureCard(icon: Icons.headphones_outlined, title: 'Listen', subtitle: 'Audio and music'),
                _HomeFeatureCard(
                  icon: Icons.chat_bubble_outline,
                  title: 'Inbox',
                  subtitle: 'Your conversations',
                  onTap: widget.onOpenInbox,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Public posts', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              if (WinnaApiConfig.isConfigured)
                IconButton(tooltip: 'Refresh public posts', onPressed: _reloadFeed, icon: const Icon(Icons.refresh)),
            ]),
            const SizedBox(height: 8),
            _buildPublicFeed(context),
          ],
        ),
      ),
    );
  }
}

class _GuestViewTrackedPostCard extends StatefulWidget {
  const _GuestViewTrackedPostCard({
    super.key,
    required this.itemId,
    required this.scrollController,
    required this.enabled,
    required this.onViewed,
    required this.child,
  });

  final String itemId;
  final ScrollController scrollController;
  final bool enabled;
  final Future<void> Function(String contentId) onViewed;
  final Widget child;

  @override
  State<_GuestViewTrackedPostCard> createState() => _GuestViewTrackedPostCardState();
}

class _GuestViewTrackedPostCardState extends State<_GuestViewTrackedPostCard> {
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_scheduleCheck);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibility());
  }

  @override
  void didUpdateWidget(covariant _GuestViewTrackedPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_scheduleCheck);
      widget.scrollController.addListener(_scheduleCheck);
    }
    if (oldWidget.itemId != widget.itemId) _reported = false;
    _scheduleCheck();
  }

  void _scheduleCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisibility();
    });
  }

  void _checkVisibility() {
    if (!mounted || _reported || !widget.enabled || !widget.scrollController.hasClients) return;
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return;
    final top = render.localToGlobal(Offset.zero).dy;
    final bottom = top + render.size.height;
    final media = MediaQuery.of(context);
    final visibleTop = media.padding.top;
    final visibleBottom = media.size.height - media.padding.bottom - 80;
    final visibleHeight = (bottom.clamp(visibleTop, visibleBottom) -
        top.clamp(visibleTop, visibleBottom)).clamp(0.0, render.size.height);
    if (render.size.height > 0 && visibleHeight / render.size.height >= 0.5) {
      _reported = true;
      unawaited(widget.onViewed(widget.itemId));
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_scheduleCheck);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PublicPostCard extends StatelessWidget {
  const _PublicPostCard({required this.item, required this.onRequireAuth, this.scrollController, this.isVisible = true, this.showLiveRing = false});
  final PublicContentItem item;
  final Future<bool> Function() onRequireAuth;
  final ScrollController? scrollController;
  final bool isVisible;
  final bool showLiveRing;

  Future<void> _openLive(BuildContext context) async {
    final authenticated = await onRequireAuth();
    if (!authenticated || !context.mounted) return;
    final authorId = item.authorId;
    if (authorId == null || authorId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Creator Live session could not be identified.')),
      );
      return;
    }
    final service = WinnaLiveService();
    try {
      final sessions = await service.fetchActive();
      Map<String, dynamic>? match;
      for (final session in sessions) {
        final user = session['user'] is Map ? session['user'] as Map : null;
        final sessionUserId = (session['userId'] ?? session['creatorId'] ?? user?['id'])?.toString();
        if (sessionUserId == authorId) {
          match = session;
          break;
        }
      }
      if (match == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This creator is no longer live.')),
          );
        }
        return;
      }
      final sessionId = match['id']?.toString();
      if (sessionId == null || sessionId.isEmpty) {
        throw const FormatException('Live session ID is missing.');
      }
      final connection = await service.join(sessionId);
      if (!context.mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WinnaLiveRoomScreen(connection: connection, isHost: false),
      ));
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open Live: $error')),
        );
      }
    } finally {
      await service.close();
    }
  }

  Future<void> _open(BuildContext context) async {
    WinnaHomeFeedVideo.pauseAll();
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaPublicContentDetailScreen(item: item),
    ));
    if (context.mounted) WinnaHomeFeedVideo.resumeVisible();
  }

  Widget _mediaPreview(BuildContext context) {
    final mediaUrl = item.mediaUrl;
    final thumbnailUrl = item.thumbnailUrl;
    final isVideo = item.type == 'VIDEO';
    if (item.type == 'AUDIO') {
      return Container(
        height: 86,
        decoration: BoxDecoration(
          color: const Color(0xFFEAF8FF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.headphones, color: _blue, size: 30),
          SizedBox(width: 10),
          Text('Audio post', style: TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
    }
    if (isVideo && scrollController != null) {
      return WinnaHomeFeedVideo(item: item, scrollController: scrollController!, isVisible: isVisible);
    }
    final previewUrl = isVideo ? thumbnailUrl : mediaUrl;
    if (previewUrl == null || previewUrl.isEmpty) {
      if (!isVideo) return const SizedBox.shrink();
      return Container(
        height: 160,
        decoration: BoxDecoration(
          color: const Color(0xFFEAF8FF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(child: Icon(Icons.play_circle_outline, color: _blue, size: 48)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(alignment: Alignment.center, children: [
        Image.network(
          previewUrl,
          width: double.infinity,
          height: 220,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : const SizedBox(
                  height: 220,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
          errorBuilder: (_, __, ___) => const SizedBox(
            height: 160,
            child: Center(child: Icon(Icons.broken_image_outlined, size: 38)),
          ),
        ),
        if (isVideo)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
            child: const Icon(Icons.play_arrow, color: Colors.white, size: 34),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final author = item.authorName?.trim().isNotEmpty == true
        ? item.authorName!
        : 'WINNA member';
    final username = item.username;
    final heading = item.title?.trim();
    return Card(
      color: _panel,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: showLiveRing && item.isLive ? () => _openLive(context) : null,
                child: _WinnaFeedCreatorAvatar(
                  imageUrl: item.avatarUrl ?? '',
                  isLive: showLiveRing && item.isLive,
                  isOnline: item.isOnline,
                  radius: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(author, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF111827))),
                if (username != null && username.isNotEmpty)
                  Text('@$username', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ])),
              Text(item.type, style: const TextStyle(
                color: _blue, fontSize: 11, fontWeight: FontWeight.bold,
              )),
            ]),
            if (heading != null && heading.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(heading, style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              )),
            ],
            if (item.body?.isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Text(item.body!, maxLines: 4, overflow: TextOverflow.ellipsis),
            ],
            if ((item.mediaUrl?.isNotEmpty == true) || item.type == 'VIDEO' || item.type == 'AUDIO') ...[
              const SizedBox(height: 12),
              _mediaPreview(context),
            ],
            const SizedBox(height: 8),
            WinnaHomeFeedActions(item: item, ensureSignedIn: onRequireAuth),
            const SizedBox(height: 8),
            const Row(children: [
              Spacer(),
              Text('Open post', style: TextStyle(
                color: _blue, fontWeight: FontWeight.w600, fontSize: 12,
              )),
              SizedBox(width: 4),
              Icon(Icons.arrow_forward, color: _blue, size: 15),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _HomeFeatureCard extends StatelessWidget {
  const _HomeFeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: _panel,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: _blue, size: 30),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: Colors.black54, fontSize: 12)),
          ],
        ),
      ),
    ),
  );
}

class _DiscoverTab extends StatefulWidget {
  const _DiscoverTab({required this.onRequireAuth, required this.presenceRevision, this.searchOnly = false});

  final Future<bool> Function() onRequireAuth;
  final int presenceRevision;
  final bool searchOnly;

  @override
  State<_DiscoverTab> createState() => _DiscoverTabState();
}

class _DiscoverTabState extends State<_DiscoverTab> {
  static const _filters = <({String label, String? type})>[
    (label: 'All', type: null),
    (label: 'Posts', type: 'POST'),
    (label: 'Articles', type: 'ARTICLE'),
    (label: 'Videos', type: 'VIDEO'),
    (label: 'Audio', type: 'AUDIO'),
  ];

  late final PublicFeedService _service;
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _searchEnabled = false;
  bool _searchAuthPending = false;
  String? _type;
  String _selectedCategory = 'All';
  Future<PublicFeedPage>? _future;

  static const List<String> _discoverCategories = [
    'All', 'Music', 'Gaming', 'Sports', 'Education', 'Lifestyle', 'Comedy',
  ];

  static const Map<String, List<String>> _categoryKeywords = {
    'Music': ['music', 'song', 'audio', 'sing', 'singer', 'beat', 'dj', 'concert'],
    'Gaming': ['game', 'gaming', 'gamer', 'playstation', 'xbox', 'mobile game'],
    'Sports': ['sport', 'football', 'soccer', 'basketball', 'tennis', 'match', 'team'],
    'Education': ['learn', 'lesson', 'education', 'tutorial', 'how to', 'study', 'class'],
    'Lifestyle': ['lifestyle', 'travel', 'food', 'fashion', 'beauty', 'daily', 'fitness'],
    'Comedy': ['comedy', 'funny', 'joke', 'humor', 'humour', 'laugh', 'prank'],
  };

  bool _matchesCategory(PublicContentItem item) {
    if (_selectedCategory == 'All') return true;
    final keywords = _categoryKeywords[_selectedCategory] ?? const <String>[];
    final searchable = [
      item.title ?? '', item.body ?? '', item.authorName ?? '', item.username ?? '',
    ].join(' ').toLowerCase();
    return keywords.any(searchable.contains);
  }


  @override
  void initState() {
    super.initState();
    _service = PublicFeedService();
    if (WinnaApiConfig.isConfigured) _load();
    _search.addListener(() => setState(() {}));
  }

  void _load() {
    setState(() => _future = _service.fetchPage(type: _type, limit: 20));
  }

  @override
  void didUpdateWidget(covariant _DiscoverTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presenceRevision != widget.presenceRevision) {
      _searchEnabled = false;
      _search.clear();
      _searchFocusNode.unfocus();
      if (WinnaApiConfig.isConfigured) _load();
    }
  }

  void _clearDiscoverFilters() {
    _search.clear();
    setState(() {
      _type = null;
      _selectedCategory = 'All';
    });
    if (WinnaApiConfig.isConfigured) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocusNode.dispose();
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final configured = WinnaApiConfig.isConfigured;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
        children: [
          if (!widget.searchOnly) Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Discover', style: TextStyle(
                      fontSize: 25, fontWeight: FontWeight.w800, color: Color(0xFF111827),
                    )),
                    SizedBox(height: 3),
                    Text('Explore posts, videos and creators',
                      style: TextStyle(fontSize: 13, color: Colors.black54)),
                  ],
                ),
              ),
              if (_type != null || _selectedCategory != 'All' || _search.text.trim().isNotEmpty)
                TextButton.icon(
                  onPressed: _clearDiscoverFilters,
                  icon: const Icon(Icons.restart_alt, size: 17),
                  label: const Text('Reset'),
                  style: TextButton.styleFrom(foregroundColor: _blue),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            focusNode: _searchFocusNode,
            readOnly: !_searchEnabled,
            onTap: _searchEnabled ? null : () async {
              if (_searchAuthPending) return;
              _searchAuthPending = true;
              FocusScope.of(context).unfocus();
              final signedIn = await widget.onRequireAuth();
              _searchAuthPending = false;
              if (!mounted || !signedIn) return;
              setState(() => _searchEnabled = true);
              _searchFocusNode.requestFocus();
            },
            decoration: InputDecoration(
              hintText: 'Search posts or creators',
              prefixIcon: const Icon(Icons.search, color: _blue),
              suffixIcon: _search.text.isEmpty ? null : IconButton(
                tooltip: 'Clear search',
                onPressed: _search.clear,
                icon: const Icon(Icons.close),
              ),
              filled: true,
              fillColor: _panel,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          if (!widget.searchOnly) SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: _filters.map((filter) {
                final selected = _type == filter.type;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.label),
                    selected: selected,
                    onSelected: (_) {
                      if (_type == filter.type) return;
                      setState(() => _type = filter.type);
                      if (configured) _load();
                    },
                    selectedColor: _blue.withValues(alpha: 0.2),
                    backgroundColor: _panel,
                    labelStyle: TextStyle(
                      color: selected ? const Color(0xFF075985) : const Color(0xFF374151),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          if (!widget.searchOnly) SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _discoverCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _discoverCategories[index];
                final selected = _selectedCategory == category;
                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedCategory = category),
                  selectedColor: _blue.withValues(alpha: 0.2),
                  backgroundColor: _panel,
                  labelStyle: TextStyle(
                    color: selected ? const Color(0xFF075985) : const Color(0xFF374151),
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          if (!widget.searchOnly) InkWell(
            key: const ValueKey('discover_live_hub_card'),
            borderRadius: BorderRadius.circular(18),
            onTap: () async {
              if (!await widget.onRequireAuth() || !mounted) return;
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const WinnaLiveHubScreen(),
              ));
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF20BFFF), Color(0xFF8B5CF6)],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Row(
                children: [
                  Icon(Icons.sensors_rounded, color: Colors.white, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('WINNA Live', style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16,
                        )),
                        SizedBox(height: 3),
                        Text('Discover creators broadcasting now', style: TextStyle(
                          color: Colors.white, fontSize: 12,
                        )),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 17),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (!configured)
            const Card(
              color: _panel,
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.cloud_off_outlined, color: _blue, size: 28),
                  SizedBox(height: 10),
                  Text('Discover will connect to public WINNA content',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                  SizedBox(height: 6),
                  Text('The server must be deployed and configured before real posts, videos and audio can appear here.',
                    style: TextStyle(color: Colors.black54)),
                ]),
              ),
            )
          else if (_future == null)
            const Center(child: CircularProgressIndicator())
          else
            FutureBuilder<PublicFeedPage>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Card(color: _panel, child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      const Text('Could not load Discover content.'),
                      TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                    ]),
                  ));
                }
                final query = _search.text.trim().toLowerCase();
                final items = (snapshot.data?.items ?? const <PublicContentItem>[]).where((item) {
                  if (!_matchesCategory(item)) return false;
                  if (query.isEmpty) return true;
                  return [
                    item.title ?? '', item.body ?? '', item.authorName ?? '', item.username ?? '',
                  ].join(' ').toLowerCase().contains(query);
                }).toList(growable: false);
                if (items.isEmpty) {
                  return const Card(color: _panel, child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Row(children: [
                      Icon(Icons.search_off, color: Colors.black45),
                      SizedBox(width: 10),
                      Expanded(child: Text('No matching content on this page. Try another search or reset your filters.',
                        style: TextStyle(color: Colors.black54))),
                    ]),
                  ));
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                      child: Text(
                        'Showing ${items.length} ${items.length == 1 ? 'result' : 'results'}',
                        style: const TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    ...items.map((item) => _PublicPostCard(item: item, onRequireAuth: widget.onRequireAuth, showLiveRing: true)),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ListenTab extends StatefulWidget {
  const _ListenTab({required this.isVisible});

  final bool isVisible;

  @override
  State<_ListenTab> createState() => _ListenTabState();
}

class _ListenTabState extends State<_ListenTab>
    with WidgetsBindingObserver, RouteAware {
  PageRoute<dynamic>? _subscribedRoute;
  bool _routeCovered = false;
  bool _resumeAfterRoute = false;
  bool _resumeAfterLifecycle = false;
  late final PublicFeedService _service;
  AudioPlayer? _player;
  Future<PublicFeedPage>? _future;
  StreamSubscription<PlayerState>? _stateSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  String? _activeItemId;
  PlayerState _playerState = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _playbackError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = PublicFeedService();
    if (WinnaApiConfig.isConfigured) {
      final player = AudioPlayer();
      _player = player;
      unawaited(player.setReleaseMode(ReleaseMode.stop));
      _stateSubscription = player.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _playerState = state);
      });
      _positionSubscription = player.onPositionChanged.listen((position) {
        if (mounted) setState(() => _position = position);
      });
      _durationSubscription = player.onDurationChanged.listen((duration) {
        if (mounted) setState(() => _duration = duration);
      });
      _load();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) _appRouteObserver.unsubscribe(this);
      _subscribedRoute = route;
      _appRouteObserver.subscribe(this, route);
    }
  }

  void _pauseForNavigation() {
    final player = _player;
    if (player != null && _playerState == PlayerState.playing) {
      _resumeAfterRoute = true;
      unawaited(player.pause());
    }
  }

  @override
  void didPushNext() {
    _routeCovered = true;
    _pauseForNavigation();
  }

  @override
  void didPopNext() {
    _routeCovered = false;
    final player = _player;
    if (_resumeAfterRoute &&
        widget.isVisible &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        player != null) {
      _resumeAfterRoute = false;
      unawaited(player.resume());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final player = _player;
    if (state != AppLifecycleState.resumed) {
      if (player != null && _playerState == PlayerState.playing) {
        _resumeAfterLifecycle = true;
        unawaited(player.pause());
      }
      return;
    }
    if (_resumeAfterLifecycle && widget.isVisible && !_routeCovered && player != null) {
      _resumeAfterLifecycle = false;
      unawaited(player.resume());
    }
  }

  void _load() {
    setState(() => _future = _service.fetchPage(type: 'AUDIO', limit: 30));
  }

  Future<void> _toggleTrack(PublicContentItem item) async {
    final player = _player;
    if (!widget.isVisible || player == null) return;
    final url = item.mediaUrl;
    if (url == null || url.isEmpty) {
      setState(() => _playbackError = 'This audio has no playable media URL.');
      return;
    }
    try {
      setState(() => _playbackError = null);
      if (_activeItemId == item.id && _playerState == PlayerState.playing) {
        await player.pause();
        return;
      }
      if (_activeItemId == item.id && _playerState == PlayerState.paused) {
        await player.resume();
        return;
      }
      setState(() {
        _activeItemId = item.id;
        _position = Duration.zero;
        _duration = Duration.zero;
      });
      await player.stop();
      await player.play(UrlSource(url));
    } catch (_) {
      if (mounted) {
        setState(() => _playbackError = 'Audio could not be played. Check the media link and connection.');
      }
    }
  }

  Future<void> _seek(double value) async {
    final total = _duration.inMilliseconds;
    if (total <= 0) return;
    final player = _player;
    if (player == null) return;
    await player.seek(Duration(milliseconds: (total * value).round()));
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  void didUpdateWidget(covariant _ListenTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible && !widget.isVisible) {
      _resumeAfterRoute = false;
      _resumeAfterLifecycle = false;
      final player = _player;
      if (player != null) unawaited(player.pause());
    }
  }

  @override
  void dispose() {
    _appRouteObserver.unsubscribe(this);
    _subscribedRoute = null;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_stateSubscription?.cancel());
    unawaited(_positionSubscription?.cancel());
    unawaited(_durationSubscription?.cancel());
    final player = _player;
    if (player != null) unawaited(player.dispose());
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!WinnaApiConfig.isConfigured) {
      return const _WatchMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Listen is ready to connect',
        message: 'Public audio and podcasts will appear here after the WINNA server and media storage are deployed and configured.',
      );
    }
    if (_future == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return FutureBuilder<PublicFeedPage>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _WatchMessage(
            icon: Icons.wifi_off_outlined,
            title: 'Could not load audio',
            message: 'Check your internet connection and try again.',
            action: TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          );
        }
        final items = snapshot.data?.items ?? const <PublicContentItem>[];
        if (items.isEmpty) {
          return const _WatchMessage(
            icon: Icons.headphones_outlined,
            title: 'No public audio yet',
            message: 'Public music and podcast episodes will appear here when creators publish them.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (_playbackError != null) ...[
              const SizedBox(height: 12),
              Text(_playbackError!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 16),
            ...items.map((item) {
              final isActive = _activeItemId == item.id;
              final isPlaying = isActive && _playerState == PlayerState.playing;
              final title = item.title?.trim().isNotEmpty == true
                  ? item.title!.trim()
                  : 'Untitled audio';
              final author = item.authorName?.trim().isNotEmpty == true
                  ? item.authorName!.trim()
                  : 'WINNA creator';
              final max = isActive && _duration.inMilliseconds > 0
                  ? _duration.inMilliseconds.toDouble()
                  : 1.0;
              final value = isActive
                  ? _position.inMilliseconds.clamp(0, max.toInt()).toDouble()
                  : 0.0;
              return Card(
                color: _panel,
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Row(children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: _blue.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.music_note, color: _blue, size: 28),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text(author, style: const TextStyle(color: Colors.black54, fontSize: 12)),
                          ],
                        )),
                        IconButton(
                          tooltip: isPlaying ? 'Pause audio' : 'Play audio',
                          onPressed: () => _toggleTrack(item),
                          icon: Icon(isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                            color: _blue, size: 38),
                        ),
                      ]),
                      if (isActive) ...[
                        Slider(
                          value: value,
                          max: max,
                          onChanged: _duration.inMilliseconds > 0 ? _seek : null,
                        ),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text(_formatDuration(_position), style: const TextStyle(color: Colors.black54, fontSize: 11)),
                          Text(_formatDuration(_duration), style: const TextStyle(color: Colors.black54, fontSize: 11)),
                        ]),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _WatchTab extends StatefulWidget {
  const _WatchTab({required this.isVisible, required this.ensureSignedIn, required this.presenceRevision});

  final int presenceRevision;
  final bool isVisible;
  final Future<bool> Function() ensureSignedIn;

  @override
  State<_WatchTab> createState() => _WatchTabState();
}

class _WatchTabState extends State<_WatchTab> with WidgetsBindingObserver {
  late final PublicFeedService _service;
  Future<PublicFeedPage>? _future;
  final PageController _pageController = PageController();
  int _activePage = 0;
  bool _appResumed = true;
  String _selectedFeedMode = 'FOR_YOU';
  final List<PublicContentItem> _extraVideos = [];
  final Map<String, ({bool isLive, bool isOnline})> _watchPresenceOverrides = {};
  String? _nextCursor;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _paginationFinished = false;
  final WinnaAuthService _authService = WinnaAuthService();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appResumed = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _service = PublicFeedService();
    if (WinnaApiConfig.isConfigured) _load();
  }

  void _load() {
    _extraVideos.clear();
    _nextCursor = null;
    _loadingMore = false;
    _loadMoreFailed = false;
    _paginationFinished = false;
    if (_selectedFeedMode == 'FOLLOWING') {
      unawaited(_loadFollowing());
      return;
    }
    if (_selectedFeedMode == 'FOR_YOU') {
      unawaited(_loadForYou());
      return;
    }
    setState(() => _future = _service.fetchPage(
      type: 'VIDEO',
      mode: _selectedFeedMode,
      limit: 20,
    ));
  }

  Future<void> _loadForYou() async {
    final token = await _authService.accessToken();
    if (!mounted) return;
    setState(() => _future = _service.fetchPage(
      type: 'VIDEO',
      mode: 'FOR_YOU',
      accessToken: token,
      limit: 20,
    ));
  }

  Future<void> _loadFollowing() async {
    final signedIn = await widget.ensureSignedIn();
    if (!signedIn) return;
    final token = await _authService.accessToken();
    if (token == null || token.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please sign in again to view Following videos.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _future = _service.fetchPage(
      type: 'VIDEO',
      mode: 'FOLLOWING',
      accessToken: token,
      limit: 20,
    ));
  }

  Future<void> _selectFeedMode(String mode) async {
    if (mode == _selectedFeedMode) return;
    String? token;
    if (mode == 'FOLLOWING') {
      final signedIn = await widget.ensureSignedIn();
      if (!signedIn) return;
      token = await _authService.accessToken();
      if (token == null || token.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please sign in again to view Following videos.')),
          );
        }
        return;
      }
    } else if (mode == 'FOR_YOU') {
      token = await _authService.accessToken();
    }
    if (!mounted) return;
    setState(() {
      _selectedFeedMode = mode;
      _activePage = 0;
      _extraVideos.clear();
      _nextCursor = null;
      _loadingMore = false;
      _loadMoreFailed = false;
      _paginationFinished = false;
      _future = _service.fetchPage(
        type: 'VIDEO',
        mode: mode,
        accessToken: token,
        limit: 20,
      );
    });
    if (_pageController.hasClients) _pageController.jumpToPage(0);
  }

  Future<void> _openVideoUpload() async {
    if (!await widget.ensureSignedIn()) return;
    if (!mounted) return;
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const WinnaVideoUploadScreen(),
      ),
    );
    if (published == true && mounted) {
      setState(() {
        _activePage = 0;
        _extraVideos.clear();
        _nextCursor = null;
        _paginationFinished = false;
      });
      if (_pageController.hasClients) _pageController.jumpToPage(0);
      _load();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Video published. Refreshing Watch…')),
      );
    }
  }

  Future<void> _loadMoreVideos(String cursor, Set<String> existingIds) async {
    if (_loadingMore || cursor.isEmpty) return;
    final mode = _selectedFeedMode;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      String? token;
      if (mode == 'FOLLOWING' || mode == 'FOR_YOU') {
        token = await _authService.accessToken();
      }
      final page = await _service.fetchPage(
        type: 'VIDEO',
        mode: mode,
        accessToken: token,
        cursor: cursor,
        limit: 20,
      );
      if (!mounted || mode != _selectedFeedMode) return;
      final knownIds = <String>{...existingIds, ..._extraVideos.map((item) => item.id)};
      for (final item in page.items) {
        if (knownIds.add(item.id)) _extraVideos.add(item);
      }
      _nextCursor = page.nextCursor;
      _paginationFinished = page.nextCursor == null || page.items.isEmpty;
      _loadMoreFailed = false;
    } catch (_) {
      if (mounted && mode == _selectedFeedMode) {
        setState(() => _loadMoreFailed = true);
      }
    } finally {
      if (mounted && mode == _selectedFeedMode) {
        setState(() => _loadingMore = false);
      }
    }
  }

  @override
  void didUpdateWidget(covariant _WatchTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) setState(() {});
    if (oldWidget.presenceRevision != widget.presenceRevision) {
      unawaited(_refreshWatchPresence());
    }
  }

  Future<void> _refreshWatchPresence() async {
    final currentFuture = _future;
    if (currentFuture == null || !WinnaApiConfig.isConfigured) return;
    try {
      final current = await currentFuture;
      if (!mounted) return;
      String? token;
      if (_selectedFeedMode == 'FOLLOWING' || _selectedFeedMode == 'FOR_YOU') {
        token = await _authService.accessToken();
      }
      final latest = await _service.fetchPage(type: 'VIDEO', mode: _selectedFeedMode,
        accessToken: token, limit: 20);
      if (!mounted) return;
      final byId = {for (final item in latest.items) item.id: item};
      setState(() {
        for (final item in current.items) {
          final fresh = byId[item.id];
          if (fresh != null) {
            _watchPresenceOverrides[item.id] = (isLive: fresh.isLive, isOnline: fresh.isOnline);
          }
        }
        for (final item in _extraVideos) {
          final fresh = byId[item.id];
          if (fresh != null) {
            _watchPresenceOverrides[item.id] = (isLive: fresh.isLive, isOnline: fresh.isOnline);
          }
        }
      });
    } catch (_) { /* Keep the last known Watch feed and playback state. */ }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed != resumed && mounted) setState(() => _appResumed = resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _service.close();
    _authService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!WinnaApiConfig.isConfigured) {
      return const _WatchMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Watch is ready to connect',
        message: 'Public videos will appear here after the WINNA server and media storage are deployed and configured.',
      );
    }
    if (_future == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return FutureBuilder<PublicFeedPage>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _WatchMessage(
            icon: Icons.wifi_off_outlined,
            title: 'Could not load videos',
            message: 'Check your internet connection and try again.',
            action: TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          );
        }
        final allVideos = [
          ...(snapshot.data?.items ?? const <PublicContentItem>[]),
          ..._extraVideos,
        ].where((item) => item.type == 'VIDEO').toList(growable: false);
        final videos = allVideos.map((item) {
          final presence = _watchPresenceOverrides[item.id];
          return presence == null ? item : item.copyWithPresence(
            isLive: presence.isLive, isOnline: presence.isOnline);
        }).toList(growable: false);
        if (allVideos.isEmpty) {
          final emptyTitle = switch (_selectedFeedMode) {
            'FOLLOWING' => 'No videos from followed creators yet',
            'TRENDING' => 'No trending videos this week yet',
            _ => 'No public videos yet',
          };
          final emptyMessage = _selectedFeedMode == 'FOLLOWING'
              ? 'Videos from accounts you follow will appear here.'
              : _selectedFeedMode == 'TRENDING'
                  ? 'Popular public videos from the last seven days will appear here.'
                  : 'When creators publish public videos, they will appear here.';
          return _WatchMessage(
            icon: Icons.video_library_outlined,
            title: emptyTitle,
            message: emptyMessage,
            action: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton.icon(
                  onPressed: _openVideoUpload,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Upload video'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    if (!await widget.ensureSignedIn() || !mounted) return;
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const WinnaLiveHubScreen(),
                    ));
                  },
                  icon: const Icon(Icons.sensors_rounded, color: Colors.red),
                  label: const Text('Open WINNA Live'),
                ),
              ],
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              key: ValueKey('watch_video_feed_$_selectedFeedMode'),
              controller: _pageController,
              scrollDirection: Axis.vertical,
              itemCount: videos.length,
              onPageChanged: (index) {
                setState(() => _activePage = index);
                final cursor = _paginationFinished ? null : (_nextCursor ?? snapshot.data?.nextCursor);
                if (cursor != null && index >= videos.length - 3) {
                  unawaited(_loadMoreVideos(
                    cursor,
                    videos.map((video) => video.id).toSet(),
                  ));
                }
              },
              itemBuilder: (context, index) => _WatchVideoPage(
                key: ValueKey(videos[index].id),
                item: videos[index],
                isActive: widget.isVisible && _appResumed && index == _activePage,
                ensureSignedIn: widget.ensureSignedIn,
              ),
            ),
            Positioned(
              top: 8,
              left: 12,
              child: SafeArea(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _WatchFeedModeButton(
                        label: 'For You',
                        selected: _selectedFeedMode == 'FOR_YOU',
                        onTap: () => _selectFeedMode('FOR_YOU'),
                      ),
                      _WatchFeedModeButton(
                        label: 'Following',
                        selected: _selectedFeedMode == 'FOLLOWING',
                        onTap: () => _selectFeedMode('FOLLOWING'),
                      ),
                      _WatchFeedModeButton(
                        label: 'Trending',
                        selected: _selectedFeedMode == 'TRENDING',
                        onTap: () => _selectFeedMode('TRENDING'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: SafeArea(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: Colors.red.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(22),
                      child: TextButton.icon(
                        key: const ValueKey('watch_live_button'),
                        onPressed: () async {
                          if (!await widget.ensureSignedIn() || !mounted) return;
                          await Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => const WinnaLiveHubScreen(),
                          ));
                        },
                        icon: const Icon(Icons.sensors_rounded, color: Colors.white, size: 17),
                        label: const Text('LIVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: Colors.black45,
                      shape: const CircleBorder(),
                      child: IconButton(
                        key: const ValueKey('watch_upload_button'),
                        tooltip: 'Upload video',
                        onPressed: _openVideoUpload,
                        icon: const Icon(Icons.add_rounded, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: Colors.black45,
                      shape: const CircleBorder(),
                      child: IconButton(
                        key: const ValueKey('watch_search_button'),
                        tooltip: 'Search videos',
                        onPressed: () async {
                          final selected = await showSearch<PublicContentItem?>(
                            context: context,
                            delegate: _WatchVideoSearchDelegate(allVideos),
                          );
                          if (!mounted || selected == null) return;
                          final index = allVideos.indexWhere((video) => video.id == selected.id);
                          if (index >= 0) {
                            setState(() => _activePage = index);
                            _pageController.jumpToPage(index);
                          }
                        },
                        icon: const Icon(Icons.search_rounded, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_loadingMore)
              const Positioned(
                bottom: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                ),
              )
            else if (_loadMoreFailed)
              Positioned(
                bottom: 12,
                left: 0,
                right: 0,
                child: Center(
                  child: TextButton.icon(
                    onPressed: () {
                      final cursor = _nextCursor ?? snapshot.data?.nextCursor;
                      if (cursor != null && cursor.isNotEmpty) {
                        unawaited(_loadMoreVideos(
                          cursor,
                          videos.map((video) => video.id).toSet(),
                        ));
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                    label: const Text('Retry loading videos', style: TextStyle(color: Colors.white)),
                    style: TextButton.styleFrom(backgroundColor: Colors.black54),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WatchFeedModeButton extends StatelessWidget {
  const _WatchFeedModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: selected ? _blue.withValues(alpha: 0.9) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

class _WatchVideoSearchDelegate extends SearchDelegate<PublicContentItem?> {
  _WatchVideoSearchDelegate(this.videos);

  final List<PublicContentItem> videos;

  List<PublicContentItem> get _matches {
    final queryText = query.trim().toLowerCase();
    if (queryText.isEmpty) return videos.take(12).toList(growable: false);
    return videos.where((video) {
      final searchable = [
        video.title ?? '',
        video.body ?? '',
        video.authorName ?? '',
        video.username ?? '',
      ].join(' ').toLowerCase();
      return searchable.contains(queryText);
    }).toList(growable: false);
  }

  @override
  String get searchFieldLabel => 'Search videos and creators';

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        tooltip: 'Clear search',
        onPressed: () => query = '',
        icon: const Icon(Icons.clear),
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    tooltip: 'Close search',
    onPressed: () => Navigator.of(context).pop(),
    icon: const Icon(Icons.arrow_back),
  );

  @override
  Widget buildResults(BuildContext context) => _buildMatches(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildMatches(context);

  Widget _buildMatches(BuildContext context) {
    final matches = _matches;
    if (matches.isEmpty) {
      return const Center(child: Text('No matching videos found.'));
    }
    return ListView.separated(
      itemCount: matches.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final video = matches[index];
        final title = video.title?.trim().isNotEmpty == true
            ? video.title!.trim()
            : 'Untitled video';
        final creator = video.authorName?.trim().isNotEmpty == true
            ? video.authorName!.trim()
            : 'WINNA creator';
        return ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFE7F6FD),
            child: Icon(Icons.play_arrow_rounded, color: _blue),
          ),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            video.username?.trim().isNotEmpty == true
                ? '@${video.username!.trim()}'
                : creator,
          ),
          onTap: () => Navigator.of(context).pop(video),
        );
      },
    );
  }
}

class _WatchMessage extends StatelessWidget {
  const _WatchMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _blue, size: 48),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    ),
  );
}

class _WatchVideoPage extends StatefulWidget {
  const _WatchVideoPage({super.key, required this.item, required this.isActive, required this.ensureSignedIn});

  final PublicContentItem item;
  final bool isActive;
  final Future<bool> Function() ensureSignedIn;

  @override
  State<_WatchVideoPage> createState() => _WatchVideoPageState();
}

class _WatchVideoPageState extends State<_WatchVideoPage>
    with WidgetsBindingObserver, RouteAware {
  PageRoute<dynamic>? _subscribedRoute;
  VideoPlayerController? _controller;
  Timer? _authorizationRefreshTimer;
  HlsPlaybackAuthorization? _playbackAuthorization;
  bool _refreshingAuthorization = false;
  final GlobalKey<_WatchVideoActionsState> _actionsKey = GlobalKey<_WatchVideoActionsState>();
  bool _showLikeBurst = false;
  late final PublicFeedService _viewService;
  late final WinnaAuthService _viewAuthService;
  bool _failed = false;
  bool _initializing = false;
  bool _userPausedPlayback = false;
  bool _routeCovered = false;
  bool _completionRecorded = false;
  bool _recordingView = false;
  bool _completionPending = false;
  int _lastReportedSecond = 0;
  final WatchPlaybackProgressTracker _watchProgress = WatchPlaybackProgressTracker();
  bool _isSeeking = false;
  double? _seekPositionMs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _viewService = PublicFeedService();
    _viewAuthService = WinnaAuthService();
    if (widget.isActive && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      unawaited(_initialize());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        _appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      _appRouteObserver.subscribe(this, route);
    }
  }

  void _resumePlaybackIfAllowed() {
    final controller = _controller;
    if (!_userPausedPlayback && !_routeCovered && widget.isActive &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        controller != null &&
        controller.value.isInitialized) {
      unawaited(controller.play());
    }
  }

  @override
  void didPushNext() {
    _authorizationRefreshTimer?.cancel();
    _routeCovered = true;
    _watchProgress.resetPosition();
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      unawaited(controller.pause());
    }
  }

  @override
  void didPopNext() {
    _routeCovered = false;
    _resumePlaybackIfAllowed();
    final authorization = _playbackAuthorization;
    if (authorization != null) _scheduleWatchAuthorizationRefresh(authorization.expiresAt);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state != AppLifecycleState.resumed) {
      _authorizationRefreshTimer?.cancel();
      _watchProgress.resetPosition();
      if (controller != null && controller.value.isInitialized) {
        unawaited(controller.pause());
      }
      return;
    }
    if (!widget.isActive || _routeCovered) return;
    if (controller == null || !controller.value.isInitialized) {
      unawaited(_initialize());
    } else {
      _resumePlaybackIfAllowed();
      final authorization = _playbackAuthorization;
      if (authorization != null) _scheduleWatchAuthorizationRefresh(authorization.expiresAt);
    }
  }

  Future<void> _disposePlaybackController() async {
    final previous = _controller;
    _controller = null;
    if (previous == null) return;
    previous.removeListener(_handlePlaybackProgress);
    try {
      await previous.dispose();
    } catch (_) {
      // A failed native player must not prevent the next automatic attempt.
    }
  }

  Future<void> _initialize() async {
    if (_initializing) return;
    _initializing = true;
    _watchProgress.reset();
    try {
    if (widget.item.type != 'VIDEO') {
      if (mounted) setState(() => _failed = true);
      return;
    }

    // Retry transient authorization/network/player failures silently.

    const maxAttempts = 3;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (!mounted) return;
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
        if (!mounted) return;
      }

      VideoPlayerController? controller;
      try {
        await _disposePlaybackController();
        final accessToken = await _viewAuthService.accessToken();
        final authorization = await _viewService.createAuthorizedPlayback(
          contentId: widget.item.id,
          accessToken: accessToken,
        );
        controller = VideoPlayerController.networkUrl(
          authorization.playlistUrl,
          httpHeaders: {'Cookie': authorization.cookieHeader},
        );
        _controller = controller;
        await controller.initialize();
        await controller.setLooping(true);
        controller.addListener(_handlePlaybackProgress);
        _playbackAuthorization = authorization;
        _scheduleWatchAuthorizationRefresh(authorization.expiresAt);
        if (!mounted) {
          await controller.dispose();
          return;
        }
        setState(() {
          _failed = false;
          _completionRecorded = false;
          _recordingView = false;
          _completionPending = false;
          _lastReportedSecond = 0;
        });
        if (!_userPausedPlayback && !_routeCovered && widget.isActive &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          await controller.play();
        }
        return;
      } catch (_) {
        if (controller != null) {
          controller.removeListener(_handlePlaybackProgress);
          if (identical(_controller, controller)) _controller = null;
          try {
            await controller.dispose();
          } catch (_) {
            // Continue with the next silent attempt.
          }
        }
      }
    }

    if (mounted) setState(() => _failed = true);
  
    } finally {
      _initializing = false;
    }
  }
  void _scheduleWatchAuthorizationRefresh(DateTime expiresAt) {
    _authorizationRefreshTimer?.cancel();
    if (!mounted || !widget.isActive || _routeCovered ||
        _userPausedPlayback ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final remaining = expiresAt.difference(DateTime.now().toUtc());
    final untilRefresh = remaining - const Duration(seconds: 30);
    final delay = untilRefresh < const Duration(seconds: 5)
        ? const Duration(seconds: 5)
        : untilRefresh;
    _authorizationRefreshTimer = Timer(delay, () {
      unawaited(_refreshWatchAuthorization());
    });
  }

  Future<void> _refreshWatchAuthorization() async {
    final previous = _controller;
    if (!mounted || _refreshingAuthorization || !widget.isActive ||
        _routeCovered || _userPausedPlayback || previous == null ||
        !previous.value.isInitialized || !previous.value.isPlaying ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _refreshingAuthorization = true;
    final position = previous.value.position;
    try {
      final accessToken = await _viewAuthService.accessToken();
      final authorization = await _viewService.createAuthorizedPlayback(
        contentId: widget.item.id,
        accessToken: accessToken,
      );
      final replacement = VideoPlayerController.networkUrl(
        authorization.playlistUrl,
        httpHeaders: {'Cookie': authorization.cookieHeader},
      );
      try {
        await replacement.initialize();
        await replacement.setLooping(true);
        final duration = replacement.value.duration;
        final safePosition = duration > Duration.zero && position >= duration
            ? Duration.zero
            : position;
        if (safePosition > Duration.zero) await replacement.seekTo(safePosition);
        if (!mounted || !widget.isActive || _routeCovered ||
            _userPausedPlayback || !identical(_controller, previous) ||
            WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
          await replacement.dispose();
          return;
        }
        await previous.pause();
        replacement.addListener(_handlePlaybackProgress);
        _controller = replacement;
        _playbackAuthorization = authorization;
        await replacement.play();
        previous.removeListener(_handlePlaybackProgress);
        await previous.dispose();
        if (mounted) {
          setState(() {});
          _scheduleWatchAuthorizationRefresh(authorization.expiresAt);
        }
      } catch (_) {
        if (identical(_controller, replacement)) {
          _controller = previous;
          _playbackAuthorization = null;
          if (previous.value.isInitialized) {
            try { await previous.play(); } catch (_) {}
          }
        }
        replacement.removeListener(_handlePlaybackProgress);
        await replacement.dispose();
        rethrow;
      }
    } catch (_) {
      // Keep the current player alive and retry authorization shortly.
      if (mounted && widget.isActive && !_routeCovered &&
          !_userPausedPlayback && identical(_controller, previous)) {
        _authorizationRefreshTimer?.cancel();
        _authorizationRefreshTimer = Timer(
          const Duration(seconds: 10),
          () => unawaited(_refreshWatchAuthorization()),
        );
      }
    } finally {
      _refreshingAuthorization = false;
    }
  }

  void _handlePlaybackProgress() {
    final controller = _controller;
    if (controller == null) return;
    final value = controller.value;
    if (!widget.isActive) {
      _watchProgress.resetPosition();
      return;
    }
    final reachedEnd = _watchProgress.observe(
      position: value.position,
      duration: value.duration,
      isPlaying: value.isPlaying,
    );
    final watchedSeconds = _watchProgress.watchedSeconds;
    if (reachedEnd && !_completionRecorded) {
      unawaited(_recordWatchProgress(completed: true));
    } else if (watchedSeconds >= 3 &&
        watchedSeconds - _lastReportedSecond >= 5) {
      unawaited(_recordWatchProgress(completed: false));
    }
  }

  Future<void> _openCreatorLive() async {
    if (!widget.item.isLive) return;
    final authenticated = await widget.ensureSignedIn();
    if (!authenticated || !mounted) return;
    final authorId = widget.item.authorId;
    if (authorId == null || authorId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Creator Live session could not be identified.')),
      );
      return;
    }
    final service = WinnaLiveService();
    try {
      final sessions = await service.fetchActive();
      Map<String, dynamic>? match;
      for (final session in sessions) {
        final user = session['user'] is Map ? session['user'] as Map : null;
        final sessionUserId =
            (session['userId'] ?? session['creatorId'] ?? user?['id'])?.toString();
        if (sessionUserId == authorId) {
          match = session;
          break;
        }
      }
      if (match == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This creator is no longer live.')),
          );
        }
        return;
      }
      final sessionId = match['id']?.toString();
      if (sessionId == null || sessionId.isEmpty) {
        throw const FormatException('Live session ID is missing.');
      }
      final connection = await service.join(sessionId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WinnaLiveRoomScreen(connection: connection, isHost: false),
      ));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open Live: $error')),
        );
      }
    } finally {
      await service.close();
    }
  }

  Future<void> _recordWatchProgress({required bool completed}) async {
    if (completed && _completionRecorded) return;
    if (_recordingView) {
      if (completed) _completionPending = true;
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final reportedSecond = _watchProgress.watchedSeconds;
    _recordingView = true;
    try {
      final token = await _viewAuthService.accessToken();
      if (token == null || token.isEmpty) return;
      await _viewService.recordWatchProgress(
        contentId: widget.item.id,
        accessToken: token,
        watchedSeconds: reportedSecond,
        completed: completed,
      );
      if (reportedSecond > _lastReportedSecond) {
        _lastReportedSecond = reportedSecond;
      }
      if (completed) _completionRecorded = true;
    } catch (_) {
      // Keep video playback independent from history recording.
    } finally {
      _recordingView = false;
      if (_completionPending && !_completionRecorded) {
        _completionPending = false;
        unawaited(_recordWatchProgress(completed: true));
      }
    }
  }

  @override
  void didUpdateWidget(covariant _WatchVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) return;
    if (!widget.isActive) _authorizationRefreshTimer?.cancel();

    final controller = _controller;
    if (!widget.isActive) {
      _watchProgress.resetPosition();
      if (controller != null && controller.value.isInitialized) {
        unawaited(controller.pause());
      }
      return;
    }

    if (_routeCovered || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    if (controller == null || !controller.value.isInitialized) {
      unawaited(_initialize());
      return;
    }
    _resumePlaybackIfAllowed();
  }

  @override
  void dispose() {
    _appRouteObserver.unsubscribe(this);
    _subscribedRoute = null;
    WidgetsBinding.instance.removeObserver(this);
    _authorizationRefreshTimer?.cancel();
    final controller = _controller;
    if (controller != null) {
      controller.removeListener(_handlePlaybackProgress);
      unawaited(controller.dispose());
    }
    _viewService.close();
    _viewAuthService.close();
    super.dispose();
  }

  Future<void> _seekToPosition(VideoPlayerController controller, double value) async {
    _watchProgress.resetPosition();
    try {
      await controller.seekTo(Duration(milliseconds: value.round()));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not seek video: $error')),
        );
      }
    } finally {
      _watchProgress.resetPosition();
      if (mounted) {
        setState(() {
          _isSeeking = false;
          _seekPositionMs = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final author = widget.item.authorName?.trim().isNotEmpty == true
        ? widget.item.authorName!
        : 'WINNA creator';
    final title = widget.item.title?.trim();
    final body = widget.item.body?.trim();
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (controller != null && controller.value.isInitialized)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: () {
                _actionsKey.currentState?.handleDoubleTapLike();
                setState(() => _showLikeBurst = true);
                Future<void>.delayed(const Duration(milliseconds: 650), () {
                  if (mounted) setState(() => _showLikeBurst = false);
                });
              },
              onTap: () {
                if (controller.value.isPlaying) {
                  _authorizationRefreshTimer?.cancel();
                  _watchProgress.resetPosition();
                  _userPausedPlayback = true;
                  unawaited(controller.pause());
                } else if (widget.isActive) {
                  _userPausedPlayback = false;
                  unawaited(controller.play());
                  final authorization = _playbackAuthorization;
                  if (authorization != null) {
                    _scheduleWatchAuthorizationRefresh(authorization.expiresAt);
                  }
                }
                setState(() {});
              },
              child: SizedBox.expand(
                child: ClipRect(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: controller.value.size.width,
                      height: controller.value.size.height,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          VideoPlayer(controller),
                          IgnorePointer(
                            child: AnimatedOpacity(
                              opacity: _showLikeBurst ? 1 : 0,
                              duration: const Duration(milliseconds: 120),
                              child: AnimatedScale(
                                scale: _showLikeBurst ? 1 : 0.55,
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutBack,
                                child: const Icon(Icons.favorite, color: Colors.white, size: 92,
                                  shadows: [Shadow(color: Colors.black54, blurRadius: 18)]),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            Center(
              child: _failed
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 44),
                      const SizedBox(height: 10),
                      const Text('Video is currently unavailable.', style: TextStyle(color: Colors.white)),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() => _failed = false);
                          unawaited(_initialize());
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retry video'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white70),
                        ),
                      ),
                    ])
                  : const CircularProgressIndicator(color: _blue),
            ),
          if (controller != null && controller.value.isInitialized)
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (context, value, child) => AnimatedOpacity(
                    opacity: value.isBuffering ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Center(
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: Colors.black45,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(12),
                        child: const CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (controller != null && controller.value.isInitialized) ...[
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (context, value, child) => Material(
                    color: Colors.black45,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: value.volume > 0 ? 'Mute video' : 'Unmute video',
                      onPressed: () => unawaited(controller.setVolume(value.volume > 0 ? 0 : 1)),
                      icon: Icon(
                        value.volume > 0 ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 76,
              bottom: bottomInset,
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller,
                builder: (context, value, child) {
                  final durationMs = value.duration.inMilliseconds;
                  final safeDurationMs = durationMs > 0 ? durationMs : 1;
                  final livePositionMs = value.position.inMilliseconds
                      .clamp(0, safeDurationMs)
                      .toDouble();
                  final displayedPositionMs = (_isSeeking && _seekPositionMs != null
                          ? _seekPositionMs!
                          : livePositionMs)
                      .clamp(0, safeDurationMs.toDouble())
                      .toDouble();
                  return SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                      trackShape: const RoundedRectSliderTrackShape(),
                    ),
                    child: Slider(
                      value: displayedPositionMs,
                      min: 0,
                      max: safeDurationMs.toDouble(),
                      activeColor: _blue,
                      inactiveColor: Colors.white38,
                      onChangeStart: durationMs > 0
                          ? (value) => setState(() {
                                _isSeeking = true;
                                _seekPositionMs = value;
                              })
                          : null,
                      onChanged: durationMs > 0
                          ? (value) => setState(() => _seekPositionMs = value)
                          : null,
                      onChangeEnd: durationMs > 0
                          ? (value) => unawaited(_seekToPosition(controller, value))
                          : null,
                    ),
                  );
                },
              ),
            ),
          ],
          Positioned(
            right: 8,
            bottom: 108 + bottomInset,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.55,
              ),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: _WatchVideoActions(
                  key: _actionsKey,
                  item: widget.item,
                  ensureSignedIn: widget.ensureSignedIn,
                ),
              ),
            ),
          ),
          Positioned(
            left: 18,
            right: 78,
            bottom: 34 + bottomInset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: widget.item.username == null || widget.item.username!.trim().isEmpty
                      ? null
                      : () async {
                          final username = widget.item.username!.trim();
                          final profileService = WinnaProfileService();
                          try {
                            await Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => WinnaPublicProfileScreen(
                                profileService: profileService,
                                username: username,
                                onRequireAuth: widget.ensureSignedIn,
                              ),
                            ));
                          } finally {
                            profileService.close();
                          }
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (widget.item.isLive || widget.item.isOnline) ...[
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.item.isLive ? _openCreatorLive : null,
                          child: _WinnaFeedCreatorAvatar(
                            imageUrl: widget.item.avatarUrl ?? '',
                            isLive: widget.item.isLive,
                            isOnline: widget.item.isOnline,
                            radius: 15,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(author, style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16,
                          decoration: TextDecoration.underline,
                          decorationColor: Colors.white70,
                        )),
                      ),
                      if (widget.item.username?.trim().isNotEmpty == true) ...[
                        const SizedBox(width: 5),
                        const Icon(Icons.open_in_new, color: Colors.white70, size: 13),
                      ],
                    ]),
                  ),
                ),
                if (title != null && title.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ],
                if (body != null && body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(body, maxLines: 3, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white)),
                ],
              ],
            ),
          ),
          if (controller != null && controller.value.isInitialized && !controller.value.isPlaying)
            Center(
              child: IgnorePointer(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 48,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WatchVideoActions extends StatefulWidget {
  const _WatchVideoActions({super.key, required this.item, required this.ensureSignedIn});

  final PublicContentItem item;
  final Future<bool> Function() ensureSignedIn;

  @override
  State<_WatchVideoActions> createState() => _WatchVideoActionsState();
}

class _WatchVideoActionsState extends State<_WatchVideoActions> {
  late final WinnaProfileService _service;
  late final PublicFeedService _downloadFeedService;
  late final WinnaAuthService _downloadAuthService;
  Map<String, dynamic> _engagement = {};
  bool _loaded = false;
  bool _busy = false;
  bool _loading = false;
  bool _followLoading = false;
  bool _reporting = false;
  bool _followStatusLoaded = false;
  bool _isFollowing = false;
  bool _followPending = false;
  bool _isSelf = false;

  @override
  void initState() {
    super.initState();
    _service = WinnaProfileService();
    _downloadFeedService = PublicFeedService();
    _downloadAuthService = WinnaAuthService();
    unawaited(_loadFollowStatus());
  }

  Future<void> _loadFollowStatus() async {
    final creatorId = widget.item.authorId;
    if (creatorId == null || creatorId.isEmpty) return;
    try {
      final follow = await _service.fetchFollowStatus(creatorId);
      if (!mounted) return;
      setState(() {
        _isFollowing = follow['isFollowing'] == true;
        _followPending = follow['status']?.toString() == 'PENDING';
        _isSelf = follow['isSelf'] == true || follow['status']?.toString() == 'SELF';
        _followStatusLoaded = true;
      });
    } catch (_) {
      // Keep the creator avatar visible without a follow control if status is unavailable.
    }
  }

  @override
  void dispose() {
    _service.close();
    _downloadFeedService.close();
    _downloadAuthService.close();
    super.dispose();
  }

  Future<bool> _authorize() async {
    final ok = await widget.ensureSignedIn();
    if (!mounted || !ok) return false;
    if (!_loaded) await _loadEngagement();
    return mounted && _loaded;
  }

  Future<void> _loadEngagement() async {
    if (_loading || _loaded) return;
    setState(() => _loading = true);
    try {
      final data = await _service.fetchContentEngagement(widget.item.id);
      if (mounted) setState(() { _engagement = data; _loaded = true; });
      if (!_followStatusLoaded) {
        await _loadFollowStatus();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load video activity: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _count(String key) => int.tryParse(_engagement[key]?.toString() ?? '') ?? 0;

  void handleDoubleTapLike() {
    if (_engagement['myReaction']?.toString() != 'LIKE') {
      unawaited(_toggleLike());
    }
  }

  Future<void> _reportVideo() async {
    if (_reporting || !await widget.ensureSignedIn() || !mounted) return;
    const reasons = <String, String>{
      'SPAM': 'Spam or misleading content',
      'HARASSMENT': 'Harassment or bullying',
      'HATE_OR_DISCRIMINATION': 'Hate or discrimination',
      'IMPERSONATION': 'Impersonation',
      'SCAM_OR_FRAUD': 'Scam or fraud',
      'COPYRIGHT': 'Copyright concern',
      'VIOLENCE_OR_THREATS': 'Violence or threats',
      'SEXUAL_CONTENT': 'Sexual content',
      'CHILD_SAFETY': 'Child safety concern',
      'MISINFORMATION': 'Misinformation',
      'OTHER': 'Other',
    };
    var selectedReason = 'SPAM';
    final descriptionController = TextEditingController();
    final report = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Report this video'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Choose the reason that best describes the issue.'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedReason,
                isExpanded: true,
                items: reasons.entries.map((entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => selectedReason = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descriptionController,
                maxLength: 1000,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Additional details (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'reason': selectedReason,
                'description': descriptionController.text,
              }),
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    );
    final description = descriptionController.text;
    descriptionController.dispose();
    if (report == null || !mounted) return;
    setState(() => _reporting = true);
    try {
      await _service.reportVideo(
        contentId: widget.item.id,
        reason: report['reason']!,
        description: description,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you. Your report has been submitted for review.')),
      );
    } catch (error) {
      _showError('Could not submit report', error);
    } finally {
      if (mounted) setState(() => _reporting = false);
    }
  }

  Future<void> _toggleFollow() async {
    final creatorId = widget.item.authorId;
    if (_followLoading || creatorId == null || creatorId.isEmpty || _isSelf) return;
    if (!await _authorize()) return;
    setState(() => _followLoading = true);
    try {
      if (_isFollowing) {
        await _service.unfollowUser(creatorId);
        if (!mounted) return;
        setState(() {
          _isFollowing = false;
          _followPending = false;
        });
      } else {
        final result = await _service.followUser(creatorId);
        if (!mounted) return;
        final status = result['status']?.toString();
        setState(() {
          _isFollowing = status == 'ACCEPTED';
          _followPending = status == 'PENDING';
        });
        if (_followPending) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Follow request sent')),
          );
        }
      }
    } catch (error) {
      _showError('Could not update follow', error);
    } finally {
      if (mounted) setState(() => _followLoading = false);
    }
  }

  Future<void> _toggleLike() async {
    if (_busy || !await _authorize()) return;
    final liked = _engagement['myReaction']?.toString() == 'LIKE';
    setState(() => _busy = true);
    try {
      if (liked) {
        await _service.unlikeContent(widget.item.id);
      } else {
        await _service.likeContent(widget.item.id);
      }
      final data = await _service.fetchContentEngagement(widget.item.id);
      if (mounted) setState(() => _engagement = data);
    } catch (error) {
      _showError('Could not update Like', error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSave() async {
    if (_busy || !await _authorize()) return;
    final saved = _engagement['isSaved'] == true;
    setState(() => _busy = true);
    try {
      if (saved) {
        await _service.removeSavedContent(widget.item.id);
      } else {
        await _service.saveContent(widget.item.id);
      }
      final data = await _service.fetchContentEngagement(widget.item.id);
      if (mounted) {
        setState(() => _engagement = data);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(saved ? 'Removed from Saved' : 'Saved to your collection')),
        );
      }
    } catch (error) {
      _showError('Could not update Save', error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openComments() async {
    if (!await _authorize()) return;
    await profile_detail.showWinnaCommentsSheet(
      context: context,
      profileService: _service,
      contentId: widget.item.id,
      onRequireAuth: widget.ensureSignedIn,
    );
    if (!mounted) return;
    setState(() { _loaded = false; _engagement = {}; });
    await _loadEngagement();
  }

  Future<void> _share() async {
    if (!await _authorize()) return;
    final title = widget.item.title?.trim() ?? '';
    final body = widget.item.body?.trim() ?? '';
    final text = [
      if (title.isNotEmpty) title,
      if (body.isNotEmpty) body,
      'Shared from WINNA',
      if ((widget.item.mediaUrl ?? '').isNotEmpty) widget.item.mediaUrl!,
      'Content ID: ${widget.item.id}',
    ].join('\n\n');
    try {
      await _service.recordContentShare(widget.item.id);
      final updated = await _service.fetchContentEngagement(widget.item.id);
      if (mounted) setState(() => _engagement = updated);
      await Share.share(text, subject: title.isEmpty ? 'WINNA video' : title);
    } catch (error) {
      _showError('Could not share video', error);
    }
  }

  Future<void> _downloadVideo() async {
    if (!widget.item.allowDownloads) {
      _showError('Download unavailable', 'The creator has not enabled downloads.');
      return;
    }
    // HLS videos intentionally expose no direct mediaUrl. The authenticated
    // download endpoint is the source of truth for media availability.
    if (_busy) return;
    setState(() => _busy = true);
    Directory? tempDirectory;
    final client = http.Client();
    try {
      final hasSession = await _downloadAuthService.hasSession();
      if (!hasSession) {
        throw const PublicFeedException('Sign in is required to download this video.');
      }
      final accessToken = await _downloadAuthService.accessToken();
      if (accessToken == null || accessToken.isEmpty) {
        throw const PublicFeedException('Your sign-in session has expired. Please sign in again.');
      }
      final authorizedUrl = await _downloadFeedService.createAuthorizedDownloadUrl(
        contentId: widget.item.id,
        accessToken: accessToken,
      );
      final uri = Uri.tryParse(authorizedUrl);
      if (uri == null || !uri.hasScheme || !{'http', 'https'}.contains(uri.scheme)) {
        throw const FormatException('Invalid video URL.');
      }
      final request = http.Request('GET', uri);
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Video download failed (HTTP ${response.statusCode}).');
      }
      final extension = uri.path.toLowerCase().endsWith('.mov') ? 'mov' : 'mp4';
      tempDirectory = await Directory.systemTemp.createTemp('winna_video_');
      final file = File('${tempDirectory.path}/winna_${widget.item.id}.$extension');
      await response.stream.pipe(file.openWrite());
      if (await file.length() == 0) {
        throw const FormatException('The downloaded video is empty.');
      }
      await Gal.putVideo(file.path, album: 'WINNA');
      final videoMimeType = extension == 'mov' ? MimeType.custom : MimeType.mp4Video;
      final customVideoMimeType = extension == 'mov' ? 'video/quicktime' : null;
      if (Platform.isIOS) {
        await FileSaver.instance.saveFile(
          name: 'winna_${widget.item.id}',
          file: file,
          fileExtension: extension,
          mimeType: videoMimeType,
          customMimeType: customVideoMimeType,
        );
      } else {
        await FileSaver.instance.saveToDownloads(
          name: 'winna_${widget.item.id}',
          filePath: file.path,
          fileExtension: extension,
          mimeType: videoMimeType,
          customMimeType: customVideoMimeType,
          subfolder: 'WINNA',
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(Platform.isIOS
              ? 'Video saved to Gallery and Files.'
              : 'Video saved to Gallery and Downloads/WINNA.')),
        );
      }
    } catch (error) {
      _showError('Gallery copy may be saved, but the Downloads/Files copy failed', error);
    } finally {
      client.close();
      if (tempDirectory != null) {
        try {
          await tempDirectory.delete(recursive: true);
        } catch (_) {
          // Gallery has its own saved copy; temporary cleanup can be retried by the OS.
        }
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String label, Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label: $error')),
    );
  }

  String _formatActionCount(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(value >= 10000000 ? 0 : 1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}K';
    return value.toString();
  }

  Widget _creatorFollowAvatar() {
    final avatarUrl = widget.item.avatarUrl?.trim() ?? '';
    final canFollow = !_isSelf && !_isFollowing && !_followPending;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: 50,
        height: 54,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
                image: avatarUrl.isNotEmpty
                    ? DecorationImage(image: NetworkImage(avatarUrl), fit: BoxFit.cover)
                    : null,
                color: Colors.black54,
              ),
              child: avatarUrl.isEmpty
                  ? const Icon(Icons.person, color: Colors.white, size: 25)
                  : null,
            ),
            if (!_isSelf && _followPending)
              Positioned(
                bottom: -1,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.schedule,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ),
            if (canFollow)
              Positioned(
                bottom: -1,
                child: Semantics(
                  button: true,
                  label: 'Follow creator',
                  child: GestureDetector(
                    onTap: _followLoading ? null : _toggleFollow,
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _blue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: _followLoading
                          ? const Padding(
                              padding: EdgeInsets.all(4),
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.add, color: Colors.white, size: 16),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    IconData icon,
    String tooltip,
    VoidCallback onTap, {
    bool active = false,
    String? count,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: _busy ? null : onTap,
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: 48,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: active ? Colors.white : Colors.black54,
                  shape: BoxShape.circle,
                  border: Border.all(color: active ? _blue : Colors.white38, width: active ? 1.6 : 1),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 7, offset: Offset(0, 2))],
                ),
                child: Icon(icon, color: active ? _blue : Colors.white, size: 21),
              ),
              if (count != null) ...[
                const SizedBox(height: 2),
                Text(count, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(
                  color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700,
                  shadows: [Shadow(color: Colors.black87, blurRadius: 5)],
                )),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _shareActionMenu() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: PopupMenuButton<String>(
        tooltip: 'Share options',
        onSelected: (value) {
          if (value == 'share') {
            _share();
          } else if (value == 'download') {
            _downloadVideo();
          } else if (value == 'report') {
            _reportVideo();
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem<String>(
            value: 'share',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.share_outlined),
              title: Text('Share video'),
            ),
          ),
          if (widget.item.allowDownloads)
            const PopupMenuItem<String>(
              value: 'download',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.download_outlined),
                title: Text('Download video'),
              ),
            ),
          const PopupMenuItem<String>(
            value: 'report',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.flag_outlined),
              title: Text('Report video'),
            ),
          ),
        ],
        child: SizedBox(
          width: 48,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
              ),
              child: const Icon(Icons.share_outlined, color: Colors.white, size: 21),
            ),
            if (_loaded) ...[
              const SizedBox(height: 2),
              Text(_formatActionCount(_count('shares')), style: const TextStyle(
                color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700,
                shadows: [Shadow(color: Colors.black87, blurRadius: 5)],
              )),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final liked = _engagement['myReaction']?.toString() == 'LIKE';
    final saved = _engagement['isSaved'] == true;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (widget.item.authorId != null &&
          widget.item.authorId!.isNotEmpty && _followStatusLoaded)
        _creatorFollowAvatar(),
      _button(
        liked ? Icons.favorite : Icons.favorite_border,
        'Like video',
        _toggleLike,
        active: liked,
        count: _loaded ? _formatActionCount(_count('likes')) : null,
      ),
      _button(
        Icons.mode_comment_outlined,
        'Open comments',
        _openComments,
        count: _loaded ? _formatActionCount(_count('comments')) : null,
      ),
      _shareActionMenu(),
      _button(
        saved ? Icons.bookmark : Icons.bookmark_border,
        saved ? 'Remove from saved' : 'Save video',
        _toggleSave,
        active: saved,
        count: _loaded ? _formatActionCount(_count('saves')) : null,
      ),
    ]);
  }
}

class _WinnaInboxHubScreen extends StatelessWidget {
  const _WinnaInboxHubScreen({this.initialTab = 0, this.initialConversationId, required this.onOpenFollowRequests, required this.onRequireAuth});
  final int initialTab;
  final String? initialConversationId;
  final VoidCallback onOpenFollowRequests;
  final Future<bool> Function() onRequireAuth;
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    initialIndex: initialTab.clamp(0, 1).toInt(),
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Inbox', style: TextStyle(fontWeight: FontWeight.bold)),
        bottom: const TabBar(tabs: [
          Tab(text: 'Messages', icon: Icon(Icons.chat_bubble_outline)),
          Tab(text: 'Notifications', icon: Icon(Icons.notifications_none)),
        ]),
      ),
      body: TabBarView(children: [
        WinnaInboxScreen(embedded: true, initialConversationId: initialConversationId),
        WinnaNotificationsScreen(embedded: true, onOpenFollowRequests: onOpenFollowRequests, onRequireAuth: onRequireAuth),
      ]),
    ),
  );
}

class _ProfileTab extends StatefulWidget {
  const _ProfileTab({super.key, required this.locale, required this.onLocaleChanged, required this.onOpenAccount, required this.authService, required this.onSessionChanged, required this.onRequireAuth});
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback onOpenAccount;
  final WinnaAuthService authService;
  final VoidCallback onSessionChanged;
  final Future<bool> Function() onRequireAuth;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late final WinnaProfileService _profileService;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  bool _signedIn = false;
  bool _imageUploading = false;
  double? _imageUploadProgress;
  String _imageUploadStage = 'Preparing upload…';
  bool _contentLoading = false;
  String? _error;
  String? _contentError;
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _myContent = [];
  List<Map<String, dynamic>> _playlists = [];
  int _profileContentTab = 0;

  @override
  void initState() {
    super.initState();
    _profileService = WinnaProfileService(auth: widget.authService);
    _loadProfile();
  }

  @override
  void dispose() {
    _profileService.close();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final active = await widget.authService.hasSession();
      if (!mounted) return;
      if (!active) {
        setState(() { _signedIn = false; _profile = null; _loading = false; });
        return;
      }
      final value = await _profileService.fetchMyProfile();
      if (!mounted) return;
      setState(() { _signedIn = true; _profile = value; _loading = false; });
      await _loadProfileContent();
    } catch (error) {
      if (!mounted) return;
      setState(() { _signedIn = true; _error = error.toString(); _loading = false; });
    }
  }




  Future<void> _loadProfileContent() async {
    if (!mounted) return;
    setState(() { _contentLoading = true; _contentError = null; });
    try {
      final values = await Future.wait([
        _profileService.fetchMyStats(),
        _profileService.fetchMyContent(),
        _profileService.fetchMyPlaylists(),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = values[0] as Map<String, dynamic>;
        _myContent = values[1] as List<Map<String, dynamic>>;
        _playlists = values[2] as List<Map<String, dynamic>>;
        _contentLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _contentError = error.toString(); _contentLoading = false; });
    }
  }

  Future<void> _pickProfileImage(String purpose) async {
    if (_imageUploading) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null || path.isEmpty) throw const WinnaProfileException('Could not access the selected image.');
      setState(() {
        _imageUploading = true;
        _imageUploadProgress = 0;
        _imageUploadStage = 'Preparing upload…';
      });
      final updated = await _profileService.uploadProfileImage(
        File(path),
        purpose: purpose,
        onProgress: (progress, stage) {
          if (!mounted) return;
          setState(() {
            _imageUploadProgress = progress;
            _imageUploadStage = stage;
          });
        },
      );
      if (mounted) setState(() => _profile = updated);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() { _imageUploading = false; _imageUploadProgress = null; });
    }
  }

  Future<void> _editProfile() async {
    final current = _profile;
    if (current == null) return;
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => WinnaEditProfileScreen(profileService: _profileService, profile: current)),
    );
    if (!mounted || updated == null) return;
    setState(() => _profile = updated);
    final code = updated['preferredLanguage']?.toString();
    if (code != null) {
      for (final item in WinnaApp.supportedLocales) {
        if (item.languageCode == code) { widget.onLocaleChanged(item); break; }
      }
    }
  }

  Future<void> _openSettings() async {
    final current = _profile;
    if (current == null) return;
    final signedOut = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => WinnaSettingsScreen(
        profile: current,
        locale: widget.locale,
        onLocaleChanged: widget.onLocaleChanged,
        onAccountVerification: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaAccountVerificationScreen(profileService: _profileService),
          ));
        },
        onPersonalDetails: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaPersonalDetailsScreen(profileService: _profileService),
          ));
        },
        onNotifications: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaNotificationPreferencesScreen(
              service: WinnaNotificationsService(),
            ),
          ));
        },
        onContentPlayback: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaContentPlaybackSettingsScreen(
              preferences: WinnaPlaybackPreferences(),
            ),
          ));
        },
        onPrivacy: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaPrivacySettingsScreen(
              profileService: _profileService,
              profile: current,
            ),
          ));
        },
        onLogout: _logout,
        onWalletCoins: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaWalletScreen(authService: widget.authService),
          ));
        },
        onPromote: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const WinnaPromoteScreen(),
          ));
        },
        onBlockedAccounts: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaBlockedAccountsScreen(profileService: _profileService),
          ));
        },
        onMutedAccounts: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaMutedAccountsScreen(profileService: _profileService),
          ));
        },
        onAccountPermissions: () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => WinnaAccountPermissionsScreen(profileService: _profileService),
          ));
        },
        onAccountSecurity: () async {
          final result = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
            builder: (_) => WinnaAccountSecurityScreen(authService: widget.authService),
          ));
          return result == true;
        },
      ),
    ));
    if (!mounted) return;
    if (signedOut == true) {
      setState(() { _signedIn = false; _profile = null; _myContent = []; _stats = {}; });
      widget.onSessionChanged();
      return;
    }
    await _loadProfile();
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of WINNA?'),
        content: const Text('You can continue browsing public content as a guest.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.authService.logout();
    if (!mounted) return;
    setState(() { _signedIn = false; _profile = null; _myContent = []; _stats = {}; });
    widget.onSessionChanged();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: RefreshIndicator(
      onRefresh: _loadProfile,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (_loading)
            const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()))
          else if (!_signedIn)
            _guestCard()
          else if (_profile != null)
            _signedInProfile()
          else
            _profileError(),
        ],
      ),
    ),
  );

  Widget _guestCard() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const CircleAvatar(radius: 34, backgroundColor: Color(0xFFE1F5FE),
        child: Icon(Icons.person_outline, color: _blue, size: 38)),
      const SizedBox(height: 14),
      Text('Your WINNA profile', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('Browse WINNA as a guest. Sign in or create an account to publish, follow creators and manage your profile.',
        style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 16),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: widget.onOpenAccount, icon: const Icon(Icons.login),
        label: const Text('Sign in or create account'),
        style: FilledButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white),
      )),
    ]),
  );

  Widget _signedInProfile() {
    final profile = _profile!;
    final name = profile['displayName']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? '';
    final bio = profile['bio']?.toString() ?? '';
    final avatarUrl = profile['avatarUrl']?.toString() ?? '';
    final coverUrl = profile['coverUrl']?.toString() ?? '';
    final accountType = profile['accountType']?.toString() ?? 'PERSONAL';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            tooltip: 'Add Friends',
            onPressed: _openAddFriends,
            icon: const Icon(Icons.person_add_alt_1_outlined, color: _blue, size: 27),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Share profile username',
              onPressed: username.isEmpty ? null : () => Share.share('@$username on WINNA'),
              icon: const Icon(Icons.share_outlined, color: _blue),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: _openSettings,
              icon: const Icon(Icons.more_vert, color: _blue, size: 27),
            ),
          ]),
        ],
      ),
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          Container(
            height: 142, width: double.infinity,
            decoration: BoxDecoration(color: const Color(0xFFE7F6FD),
              image: coverUrl.isNotEmpty ? DecorationImage(image: NetworkImage(coverUrl), fit: BoxFit.cover) : null),
            child: coverUrl.isEmpty ? const Center(child: Icon(Icons.landscape_outlined, color: _blue, size: 42)) : null,
          ),
          if (_imageUploading)
            Positioned.fill(
              child: ColoredBox(
                color: Color(0x99000000),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: _imageUploadProgress,
                              strokeWidth: 7,
                              strokeCap: StrokeCap.round,
                              backgroundColor: Colors.white30,
                              valueColor: AlwaysStoppedAnimation<Color>(_blue),
                            ),
                          ),
                          Text(
                            _imageUploadProgress == null
                                ? '…'
                                : '${(_imageUploadProgress! * 100).round()}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _imageUploadStage,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(right: 10, top: 10, child: IconButton.filledTonal(
            tooltip: 'Change cover photo',
            onPressed: _imageUploading ? null : () => _pickProfileImage('COVER'),
            icon: _imageUploading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.camera_alt_outlined),
          )),
          Positioned(left: 0, right: 0, bottom: 12, child: Center(child: Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(
              radius: 43, backgroundColor: Colors.white,
              child: CircleAvatar(
                radius: 39, backgroundColor: const Color(0xFFE1F5FE),
                backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                child: avatarUrl.isEmpty ? const Icon(Icons.person, color: _blue, size: 42) : null,
              ),
            ),
            Positioned(right: -2, bottom: -2, child: Material(
              color: _blue, shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _imageUploading ? null : () => _pickProfileImage('AVATAR'),
                child: const Padding(padding: EdgeInsets.all(7), child: Icon(Icons.camera_alt, color: Colors.white, size: 15)),
              ),
            )),
          ]))),
        ]),
      ),
      const SizedBox(height: 14),
      Center(child: Text(name, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold))),
      if (username.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Center(child: Text('@$username', style: const TextStyle(color: Colors.black54))),
      ),
      if (bio.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Center(child: Text(bio, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14))),
      ),
      const SizedBox(height: 8),
      Center(child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4, children: [
        Chip(
          avatar: const Icon(Icons.account_circle_outlined, size: 17, color: _blue),
          label: Text(accountType[0] + accountType.substring(1).toLowerCase()),
          backgroundColor: const Color(0xFFE7F6FD),
          side: BorderSide.none,
        ),
        Chip(
          avatar: Icon(_profile?['isPrivate'] == true ? Icons.lock_outline : Icons.public,
            size: 16, color: _blue),
          label: Text(_profile?['isPrivate'] == true ? 'Private account' : 'Public account'),
          backgroundColor: const Color(0xFFF2F7FA),
          side: BorderSide.none,
        ),
      ])),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: FilledButton.icon(
          onPressed: _editProfile, icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit profile'),
          style: FilledButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white),
        )),

      ]),
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(spacing: 12, children: [
          TextButton.icon(
            onPressed: _openSavedContent,
            icon: const Icon(Icons.bookmarks_outlined, color: _blue),
            label: const Text('Saved', style: TextStyle(color: _blue)),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      _profileStats(),
      const SizedBox(height: 18),
      _profileContent(),

    ]);
  }


  Future<void> _openSavedContent() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaSavedContentScreen(profileService: _profileService, onRequireAuth: widget.onRequireAuth),
    ));
  }

  Future<void> _openAddFriends() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaAddFriendsScreen(
        profileService: _profileService,
        onRequireAuth: widget.onRequireAuth,
      ),
    ));
  }

  Future<void> _openFollowList(String relation) async {
    final userId = _profile?['userId']?.toString();
    if (userId == null || userId.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaFollowListScreen(
        profileService: _profileService,
        userId: userId,
        relation: relation,
        onRequireAuth: widget.onRequireAuth,
      ),
    ));
    if (mounted) await _loadProfileContent();
    if (!mounted) return;
    // Follow or unfollow actions may happen on a profile opened from this list.
    // Refresh the server-owned counters after the list is closed.
    try {
      final stats = await _profileService.fetchMyStats();
      if (mounted) setState(() => _stats = stats);
    } catch (_) {
      // Keep the last confirmed counters visible if a refresh is temporarily unavailable.
    }
  }

  Widget _profileStats() {
    final values = [
      ('Posts', _stats['posts'], null),
      ('Clips', _stats['clips'], null),
      ('Followers', _stats['followers'], 'followers'),
      ('Following', _stats['following'], 'following'),
      ('Likes', _stats['likes'], null),
    ];
    return Row(
      children: values.map((entry) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: entry.$3 == null ? null : () => _openFollowList(entry.$3!),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 1),
            child: Column(children: [
              Text(entry.$2?.toString() ?? '—',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 3),
              Text(entry.$1, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: entry.$3 == null ? Colors.black54 : _blue,
                  fontWeight: entry.$3 == null ? FontWeight.normal : FontWeight.w600,
                )),
            ]),
          ),
        ),
      )).toList(),
    );
  }

  Widget _playlistContent() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          onPressed: _contentLoading ? null : _createPlaylist,
          icon: const Icon(Icons.add),
          label: const Text('Create playlist'),
          style: FilledButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white),
        ),
      ),
      const SizedBox(height: 10),
      if (_playlists.isEmpty)
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(12)),
          child: const Column(children: [
            Icon(Icons.queue_music_outlined, size: 36, color: _blue),
            SizedBox(height: 8),
            Text('No playlists yet', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('Create a playlist to organise your posts, videos and audio.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
          ]),
        )
      else
        ..._playlists.map((playlist) {
          final count = playlist['_count'] is Map
              ? (playlist['_count'] as Map)['items'] ?? 0 : 0;
          final id = playlist['id']?.toString() ?? '';
          return Card(
            color: _panel,
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE1F5FE),
                child: Icon(Icons.queue_music, color: _blue),
              ),
              title: Text(playlist['name']?.toString() ?? 'Playlist'),
              subtitle: Text('$count items · ${playlist['visibility'] ?? 'PRIVATE'}'),
              onTap: id.isEmpty ? null : () async {
                if (!await widget.onRequireAuth() || !mounted) return;
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => WinnaPlaylistDetailScreen(
                    playlistId: id,
                    profileService: _profileService,
                    ownContent: _myContent,
                  ),
                ));
                if (mounted) await _loadProfileContent();
              },
              trailing: IconButton(
                tooltip: 'Delete playlist',
                icon: const Icon(Icons.delete_outline),
                onPressed: id.isEmpty ? null : () => _deletePlaylist(id),
              ),
            ),
          );
        }),
    ]);
  }

  Future<void> _createPlaylist() async {
    if (!await widget.onRequireAuth() || !mounted) return;
    final name = TextEditingController();
    final description = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create playlist'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 80,
            decoration: const InputDecoration(labelText: 'Playlist name')),
          TextField(controller: description, maxLength: 500,
            decoration: const InputDecoration(labelText: 'Description')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Create')),
        ],
      ),
    );
    final playlistName = name.text.trim();
    final playlistDescription = description.text.trim();
    name.dispose();
    description.dispose();
    if (result != true || playlistName.isEmpty || !mounted) return;
    try {
      await _profileService.createPlaylist(name: playlistName, description: playlistDescription);
      await _loadProfileContent();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _deletePlaylist(String id) async {
    if (!await widget.onRequireAuth() || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete playlist?'),
        content: const Text('The playlist and its item links will be removed. Your original posts and videos will remain.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _profileService.deletePlaylist(id);
      await _loadProfileContent();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Widget _profileContent() {
    final tabs = const ['Posts', 'Clips', 'Playlists'];
    final visible = _myContent.where((item) {
      final type = item['type']?.toString().toUpperCase();
      if (_profileContentTab == 0) return type == 'POST' || type == 'ARTICLE';
      if (_profileContentTab == 1) return type == 'VIDEO';
      return false;
    }).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: List.generate(tabs.length, (index) => Expanded(
        child: InkWell(
          onTap: () => setState(() => _profileContentTab = index),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(
                color: _profileContentTab == index ? _blue : Colors.black12,
                width: _profileContentTab == index ? 2.5 : 1,
              )),
            ),
            child: Text(tabs[index], textAlign: TextAlign.center,
              style: TextStyle(fontWeight: _profileContentTab == index ? FontWeight.bold : FontWeight.normal,
                color: _profileContentTab == index ? _blue : Colors.black54)),
          ),
        ),
      ))),
      const SizedBox(height: 12),
      if (_contentLoading)
        const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
      else if (_contentError != null)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Text(_contentError!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
            TextButton(onPressed: _loadProfileContent, child: const Text('Retry')),
          ]),
        )
      else if (_profileContentTab == 2)
        _playlistContent()
      else if (visible.isEmpty)
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Icon(_profileContentTab == 0 ? Icons.grid_on_outlined : Icons.play_circle_outline,
              size: 34, color: _blue),
            const SizedBox(height: 8),
            Text(_profileContentTab == 0 ? 'No posts yet' : 'No clips yet',
              style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Content you publish will appear here.',
              style: TextStyle(color: Colors.black54)),
          ]),
        )
      else if (_profileContentTab == 0)
        ...visible.map(_profilePostCard)
      else
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: visible.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 8, mainAxisSpacing: 8,
            childAspectRatio: 0.82,
          ),
          itemBuilder: (context, index) => _profileClipCard(visible[index]),
        ),
    ]);
  }

  Future<void> _openProfileContentItem(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    WinnaHomeFeedVideo.pauseAll();
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaPublicContentDetailScreen(
        item: PublicContentItem.fromJson(item),
      ),
    ));
    if (mounted) WinnaHomeFeedVideo.resumeVisible();
  }

  Widget _profilePostCard(Map<String, dynamic> item) {
    final title = item['title']?.toString();
    final body = item['body']?.toString() ?? '';
    final status = item['status']?.toString() ?? '';
    final media = item['media'] is Map
        ? Map<String, dynamic>.from(item['media'] as Map)
        : <String, dynamic>{};
    final preview = (media['thumbnailUrl'] ?? media['mediaUrl'] ?? media['url'])?.toString();
    return Card(
      color: _panel, elevation: 0, margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProfileContentItem(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null && title.isNotEmpty)
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            if (body.isNotEmpty) Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(body, maxLines: 5, overflow: TextOverflow.ellipsis),
            ),
            if (preview != null && preview.isNotEmpty) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  preview,
                  width: double.infinity,
                  height: 190,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 100,
                    color: const Color(0xFFE7F6FD),
                    child: const Center(child: Icon(Icons.image_not_supported_outlined, color: _blue)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(children: [
              Text(item['type']?.toString() ?? 'POST',
                style: const TextStyle(color: _blue, fontSize: 11, fontWeight: FontWeight.bold)),
              const Spacer(),
              if (status.isNotEmpty) Text(status,
                style: const TextStyle(color: Colors.black45, fontSize: 11)),
              const SizedBox(width: 5),
              const Icon(Icons.open_in_new, color: Colors.black38, size: 14),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _profileClipCard(Map<String, dynamic> item) {
    final media = item['media'] is Map
        ? Map<String, dynamic>.from(item['media'] as Map)
        : <String, dynamic>{};
    final thumbnail = (media['thumbnailUrl'] ?? media['mediaUrl'] ?? media['url'])?.toString();
    final title = item['title']?.toString() ?? 'Clip';
    return Material(
      color: const Color(0xFFE7F6FD),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProfileContentItem(item),
        child: Stack(fit: StackFit.expand, children: [
          if (thumbnail != null && thumbnail.isNotEmpty)
            Image.network(thumbnail, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.videocam_outlined, color: _blue))),
          const Align(alignment: Alignment.center,
            child: Icon(Icons.play_circle_fill, color: Colors.white, size: 38)),
          Positioned(left: 8, right: 8, bottom: 8,
            child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold,
                shadows: [Shadow(color: Colors.black87, blurRadius: 5)]))),
        ]),
      ),
    );
  }

  Widget _profileError() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)),
    child: Column(children: [
      const Icon(Icons.cloud_off_outlined, color: _blue, size: 34),
      const SizedBox(height: 8),
      const Text('Could not load your profile', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      Text(_error ?? 'Please try again.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
      TextButton(onPressed: _loadProfile, child: const Text('Try again')),
    ]),
  );
}