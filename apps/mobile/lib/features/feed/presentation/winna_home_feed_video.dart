import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/public_feed_service.dart';
import '../data/winna_playback_preferences.dart';

/// Plays the Home-feed video that occupies the largest visible area.
/// Only one feed video can play at a time.
class WinnaHomeFeedVideo extends StatefulWidget {
  const WinnaHomeFeedVideo({
    super.key,
    required this.item,
    required this.scrollController,
    required this.isVisible,
  });

  /// Pause the active Home-feed video before opening another screen.
  static void pauseAll() => _WinnaHomeFeedVideoState.pauseAll();

  /// Re-evaluate visible feed videos after returning from a detail route.
  static void resumeVisible() => _WinnaHomeFeedVideoState.resumeVisible();

  final PublicContentItem item;
  final ScrollController scrollController;
  final bool isVisible;

  @override
  State<WinnaHomeFeedVideo> createState() => _WinnaHomeFeedVideoState();
}

class _WinnaHomeFeedVideoState extends State<WinnaHomeFeedVideo>
    with WidgetsBindingObserver {
  static _WinnaHomeFeedVideoState? _activePlayer;
  static final Set<_WinnaHomeFeedVideoState> _players = {};

  /// Re-evaluate visible cards after returning from a detail route.
  static void resumeVisible() {
    for (final player in _players.toList()) {
      player._visibleEnough = false;
      player._scheduleVisibilityCheck();
    }
  }

  VideoPlayerController? _controller;
  late final PublicFeedService _feedService;
  Timer? _authorizationRefreshTimer;
  HlsPlaybackAuthorization? _playbackAuthorization;
  bool _visibleEnough = false;
  bool _refreshingAuthorization = false;
  bool _loading = false;
  bool _userPaused = false;
  bool _soundOn = true;
  bool _autoplayEnabled = true;
  bool _preferencesLoaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _feedService = PublicFeedService();
    _players.add(this);
    _loadPlaybackPreferences();
    widget.scrollController.addListener(_scheduleVisibilityCheck);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibility());
  }

  Future<void> _loadPlaybackPreferences() async {
    try {
      final preferences = WinnaPlaybackPreferences();
      final autoplay = await preferences.autoplay;
      final startMuted = await preferences.startMuted;
      if (!mounted) return;
      _autoplayEnabled = autoplay;
      _soundOn = !startMuted;
      _preferencesLoaded = true;
      _scheduleVisibilityCheck();
    } catch (_) {
      _preferencesLoaded = true;
      _scheduleVisibilityCheck();
    }
  }

  @override
  void didUpdateWidget(covariant WinnaHomeFeedVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) {
      if (!widget.isVisible) {
        _visibleEnough = false;
        _pause(release: true);
      } else {
        _scheduleVisibilityCheck();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _pause(release: true);
    else _scheduleVisibilityCheck();
  }

  void _scheduleVisibilityCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisibility();
    });
  }

  void _checkVisibility() {
    if (!mounted || !_preferencesLoaded) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;
    final top = renderObject.localToGlobal(Offset.zero).dy;
    final bottom = top + renderObject.size.height;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final safeTop = MediaQuery.paddingOf(context).top + 8;
    final safeBottom = screenHeight - MediaQuery.paddingOf(context).bottom - 88;
    final visible = (bottom.clamp(safeTop, safeBottom) -
            top.clamp(safeTop, safeBottom))
        .clamp(0.0, renderObject.size.height);
    final fraction = renderObject.size.height <= 0
        ? 0.0
        : visible / renderObject.size.height;
    final shouldPlay = widget.isVisible && fraction >= 0.60;
    if (shouldPlay == _visibleEnough &&
        (!shouldPlay || !_autoplayEnabled || _controller != null)) return;
    _visibleEnough = shouldPlay;
    if (shouldPlay) {
      if (_autoplayEnabled) _activate();
    } else {
      _pause(release: true);
    }
  }

  Future<void> _activate() async {
    if (!mounted || !widget.isVisible || !_visibleEnough || _userPaused) return;
    if (widget.item.type != 'VIDEO') return;
    final previous = _activePlayer;
    if (previous != null && previous != this) previous._pause();
    _activePlayer = this;

    if (_controller == null) {
      if (_loading) return;
      setState(() { _loading = true; _error = null; });
      try {
        final authorization = await _feedService.createAuthorizedPlayback(
          contentId: widget.item.id,
        );
        final controller = VideoPlayerController.networkUrl(
          authorization.playlistUrl,
          httpHeaders: {'Cookie': authorization.cookieHeader},
        );
        await controller.initialize();
        await controller.setLooping(true);
        await controller.setVolume(_soundOn ? 1 : 0);
        if (!mounted || !_visibleEnough || _userPaused) {
          await controller.dispose();
          if (mounted) setState(() => _loading = false);
          return;
        }
        _controller = controller;
        _playbackAuthorization = authorization;
        _scheduleAuthorizationRefresh(authorization);
        await controller.play();
        if (mounted) setState(() => _loading = false);
      } catch (_) {
        if (mounted) setState(() {
          _loading = false;
          _error = 'Video could not be played.';
        });
      }
      return;
    }
    await _controller!.setVolume(_soundOn ? 1 : 0);
    final authorization = _playbackAuthorization;
    if (authorization != null) _scheduleAuthorizationRefresh(authorization);
    await _controller!.play();
    if (mounted) setState(() {});
  }

  void _scheduleAuthorizationRefresh(HlsPlaybackAuthorization authorization) {
    _authorizationRefreshTimer?.cancel();
    if (!mounted || !_visibleEnough || _userPaused) return;
    final untilExpiry = authorization.expiresAt.difference(DateTime.now().toUtc());
    final delay = untilExpiry - const Duration(seconds: 30);
    _authorizationRefreshTimer = Timer(
      delay > const Duration(seconds: 5) ? delay : const Duration(seconds: 5),
      _refreshAuthorization,
    );
  }

  Future<void> _refreshAuthorization() async {
    final previous = _controller;
    if (!mounted || _refreshingAuthorization || previous == null ||
        !_visibleEnough || _userPaused || !previous.value.isInitialized ||
        !previous.value.isPlaying) return;
    _refreshingAuthorization = true;
    final position = previous.value.position;
    try {
      final authorization = await _feedService.createAuthorizedPlayback(
        contentId: widget.item.id,
      );
      final replacement = VideoPlayerController.networkUrl(
        authorization.playlistUrl,
        httpHeaders: {'Cookie': authorization.cookieHeader},
      );
      try {
        await replacement.initialize();
        await replacement.setLooping(true);
        await replacement.setVolume(_soundOn ? 1 : 0);
        final duration = replacement.value.duration;
        final safePosition = duration > Duration.zero && position >= duration
            ? Duration.zero : position;
        if (safePosition > Duration.zero) await replacement.seekTo(safePosition);
        if (!mounted || !_visibleEnough || _userPaused ||
            !identical(_controller, previous)) {
          await replacement.dispose();
          return;
        }
        await previous.pause();
        _controller = replacement;
        _playbackAuthorization = authorization;
        await replacement.play();
        await previous.dispose();
        if (mounted) {
          setState(() {});
          _scheduleAuthorizationRefresh(authorization);
        }
      } catch (_) {
        if (identical(_controller, replacement)) {
          _controller = previous;
          _playbackAuthorization = null;
          if (mounted && _visibleEnough && !_userPaused &&
              previous.value.isInitialized) {
            try { await previous.play(); } catch (_) {}
          }
        }
        await replacement.dispose();
        rethrow;
      }
    } catch (_) {
      if (mounted && _visibleEnough && !_userPaused &&
          identical(_controller, previous)) {
        _authorizationRefreshTimer?.cancel();
        _authorizationRefreshTimer = Timer(
          const Duration(seconds: 10), () => _refreshAuthorization(),
        );
      }
    } finally {
      _refreshingAuthorization = false;
    }
  }

  void _pause({bool release = false}) {
    _authorizationRefreshTimer?.cancel();
    _visibleEnough = false;
    final controller = _controller;
    if (controller != null) {
      if (controller.value.isPlaying) controller.pause();
      if (release) {
        _controller = null;
        _playbackAuthorization = null;
        controller.dispose();
      }
    }
    if (identical(_activePlayer, this)) _activePlayer = null;
    if (mounted) setState(() {});
  }

  static void pauseAll() {
    final active = _activePlayer;
    if (active != null) active._pause();
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      _userPaused = false;
      await _activate();
      return;
    }
    if (controller.value.isPlaying) {
      _userPaused = true;
      await controller.pause();
      if (identical(_activePlayer, this)) _activePlayer = null;
    } else {
      _userPaused = false;
      await _activate();
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggleSound() async {
    _soundOn = !_soundOn;
    await _controller?.setVolume(_soundOn ? 1 : 0);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_scheduleVisibilityCheck);
    WidgetsBinding.instance.removeObserver(this);
    _players.remove(this);
    _authorizationRefreshTimer?.cancel();
    if (identical(_activePlayer, this)) _activePlayer = null;
    _controller?.dispose();
    _feedService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final thumbnail = widget.item.thumbnailUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
          if (controller?.value.isInitialized == true)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: controller!.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            )
          else if (thumbnail != null && thumbnail.isNotEmpty)
            Image.network(thumbnail, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF172033)))
          else
            const ColoredBox(color: Color(0xFF172033)),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else if (_error != null)
            Center(child: Text(_error!, style: const TextStyle(color: Colors.white)))
          else if (controller?.value.isInitialized != true)
            const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 54)),
          Positioned(
            right: 8,
            bottom: 8,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _control(
                icon: controller?.value.isPlaying == true ? Icons.pause : Icons.play_arrow,
                onTap: _togglePlayback,
                tooltip: controller?.value.isPlaying == true ? 'Pause video' : 'Play video',
              ),
              const SizedBox(width: 6),
              _control(
                icon: _soundOn ? Icons.volume_up : Icons.volume_off,
                onTap: _toggleSound,
                tooltip: _soundOn ? 'Mute video' : 'Turn sound on',
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _control({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
  }) => Material(
    color: const Color(0x99000000),
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, color: Colors.white, size: 22),
      visualDensity: VisualDensity.compact,
    ),
  );
}
