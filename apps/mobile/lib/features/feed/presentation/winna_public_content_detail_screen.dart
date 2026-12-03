import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/public_feed_service.dart';
import '../../auth/data/winna_auth_service.dart';

const _publicDetailBlue = Color(0xFF20BFFF);

class WinnaPublicContentDetailScreen extends StatefulWidget {
  const WinnaPublicContentDetailScreen({super.key, required this.item});

  final PublicContentItem item;

  @override
  State<WinnaPublicContentDetailScreen> createState() =>
      _WinnaPublicContentDetailScreenState();
}

class _WinnaPublicContentDetailScreenState
    extends State<WinnaPublicContentDetailScreen> {
  VideoPlayerController? _video;
  final PublicFeedService _playbackService = PublicFeedService();
  final WinnaAuthService _authService = WinnaAuthService();
  final AudioPlayer _audio = AudioPlayer();
  bool _audioPlaying = false;
  bool _videoLoading = false;
  String? _mediaError;
  Timer? _playbackRenewalTimer;
  DateTime? _playbackExpiresAt;
  bool _renewingPlayback = false;
  int _playbackGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.item.type == 'VIDEO') {
      _prepareVideo();
    }
  }

  Future<void> _prepareVideo() async {
    if (_videoLoading || _video != null) return;
    setState(() => _videoLoading = true);
    try {
      final accessToken = await _authService.accessToken();
      final playback = await _playbackService.createAuthorizedPlayback(
        contentId: widget.item.id,
        accessToken: accessToken,
      );
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(playback.url),
        httpHeaders: playback.headers,
      );
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _video = controller;
      _playbackExpiresAt = playback.expiresAt ??
          DateTime.now().add(Duration(seconds: playback.expiresInSeconds));
      setState(() {
        _videoLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _videoLoading = false;
          _mediaError = 'Video could not be loaded. Please try again later.';
        });
      }
    }
  }

  Future<void> _toggleVideo() async {
    final controller = _video;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      _playbackGeneration++;
      _playbackRenewalTimer?.cancel();
      await controller.pause();
    } else {
      final expiry = _playbackExpiresAt;
      if (expiry != null &&
          !expiry.isAfter(DateTime.now().add(const Duration(seconds: 45)))) {
        await _renewPlaybackAuthorization(resumeAfterRenewal: true);
      } else {
        await controller.play();
        _schedulePlaybackRenewal();
      }
    }
    if (mounted) setState(() {});
  }

  void _schedulePlaybackRenewal() {
    _playbackRenewalTimer?.cancel();
    final expiry = _playbackExpiresAt;
    if (expiry == null || !mounted || _video?.value.isPlaying != true) return;
    final seconds = expiry.difference(DateTime.now()).inSeconds - 45;
    _playbackRenewalTimer = Timer(
      Duration(seconds: seconds < 5 ? 5 : seconds),
      () {
        if (mounted && _video?.value.isPlaying == true) {
          _renewPlaybackAuthorization(resumeAfterRenewal: true);
        }
      },
    );
  }

  Future<void> _renewPlaybackAuthorization({
    required bool resumeAfterRenewal,
  }) async {
    if (_renewingPlayback || !mounted) return;
    final oldController = _video;
    if (oldController == null || !oldController.value.isInitialized) return;
    _renewingPlayback = true;
    final generation = _playbackGeneration;
    final position = oldController.value.position;
    final wasPlaying = oldController.value.isPlaying;
    VideoPlayerController? replacement;
    try {
      final accessToken = await _authService.accessToken();
      final playback = await _playbackService.createAuthorizedPlayback(
        contentId: widget.item.id,
        accessToken: accessToken,
      );
      replacement = VideoPlayerController.networkUrl(
        Uri.parse(playback.url),
        httpHeaders: playback.headers,
      );
      await replacement.initialize();
      await replacement.setLooping(true);
      final duration = replacement.value.duration;
      final resumeAt = position < duration ? position : duration;
      if (resumeAt > Duration.zero) await replacement.seekTo(resumeAt);
      if (!mounted || generation != _playbackGeneration) {
        await replacement.dispose();
        return;
      }
      final shouldPlay = resumeAfterRenewal;
      if (shouldPlay) await replacement.play();
      _video = replacement;
      _playbackExpiresAt = playback.expiresAt ??
          DateTime.now().add(Duration(seconds: playback.expiresInSeconds));
      await oldController.dispose();
      if (shouldPlay) _schedulePlaybackRenewal();
      if (mounted) setState(() {});
    } catch (error) {
      if (replacement != null && !identical(replacement, _video)) {
        await replacement.dispose();
      }
      if (mounted && generation == _playbackGeneration) {
        if (error is PublicFeedException && error.message == 'You do not have permission to watch this video.') {
          _playbackRenewalTimer?.cancel();
          await oldController.pause();
          setState(() => _mediaError = 'You do not have permission to watch this video.');
        } else if (wasPlaying) {
          _playbackRenewalTimer?.cancel();
          _playbackRenewalTimer = Timer(const Duration(seconds: 10), () {
            if (mounted && _video?.value.isPlaying == true) {
              _renewPlaybackAuthorization(resumeAfterRenewal: true);
            }
          });
        }
      }
    } finally {
      _renewingPlayback = false;
    }
  }

  Future<void> _toggleAudio(String url) async {
    try {
      if (_audioPlaying) {
        await _audio.pause();
      } else {
        await _audio.play(UrlSource(url));
      }
      if (mounted) setState(() => _audioPlaying = !_audioPlaying);
    } catch (_) {
      if (mounted) setState(() => _mediaError = 'Audio could not be played.');
    }
  }

  @override
  void dispose() {
    _playbackGeneration++;
    _playbackRenewalTimer?.cancel();
    _video?.dispose();
    _playbackService.close();
    _audio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final mediaUrl = item.mediaUrl;
    final thumbnailUrl = item.thumbnailUrl;
    final author = item.authorName?.trim().isNotEmpty == true
        ? item.authorName!
        : 'WINNA member';
    final isVideo = item.type == 'VIDEO';
    final isAudio = item.type == 'AUDIO';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Public post')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Row(children: [
            const CircleAvatar(
              backgroundColor: Color(0xFFEAF8FF),
              child: Icon(Icons.person_outline, color: _publicDetailBlue),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(author, style: const TextStyle(fontWeight: FontWeight.bold)),
                if (item.username?.isNotEmpty == true)
                  Text('@${item.username}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ],
            )),
            Text(item.type, style: const TextStyle(
              color: _publicDetailBlue, fontWeight: FontWeight.w600,
            )),
          ]),
          if (item.title?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 20),
            Text(item.title!, style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            )),
          ],
          if (isVideo && mediaUrl?.isNotEmpty == true) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: _video?.value.isInitialized == true
                  ? AspectRatio(
                      aspectRatio: _video!.value.aspectRatio > 0
                          ? _video!.value.aspectRatio : 16 / 9,
                      child: Stack(alignment: Alignment.center, children: [
                        VideoPlayer(_video!),
                        IconButton.filled(
                          onPressed: _toggleVideo,
                          iconSize: 38,
                          icon: Icon(_video!.value.isPlaying ? Icons.pause : Icons.play_arrow),
                        ),
                        Positioned(
                          left: 8, right: 8, bottom: 4,
                          child: VideoProgressIndicator(_video!, allowScrubbing: true),
                        ),
                      ]),
                    )
                  : SizedBox(
                      height: 220,
                      child: Stack(fit: StackFit.expand, children: [
                        if (thumbnailUrl?.isNotEmpty == true)
                          Image.network(thumbnailUrl!, fit: BoxFit.cover)
                        else
                          const ColoredBox(color: Color(0xFFF3F6FA)),
                        Center(child: _videoLoading
                            ? const CircularProgressIndicator()
                            : IconButton.filled(
                                onPressed: _prepareVideo,
                                icon: const Icon(Icons.play_arrow),
                              )),
                      ]),
                    ),
            ),
          ] else if (!isAudio && mediaUrl?.isNotEmpty == true) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                mediaUrl!,
                width: double.infinity,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        height: 200,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                errorBuilder: (_, __, ___) => const SizedBox(
                  height: 180,
                  child: Center(child: Icon(Icons.broken_image_outlined, size: 44)),
                ),
              ),
            ),
          ] else if (isAudio && mediaUrl?.isNotEmpty == true) ...[
            const SizedBox(height: 16),
            Card(
              color: const Color(0xFFF1F9FD),
              child: ListTile(
                leading: const Icon(Icons.headphones, color: _publicDetailBlue, size: 30),
                title: const Text('Audio post'),
                subtitle: const Text('Play audio'),
                trailing: IconButton(
                  onPressed: () => _toggleAudio(mediaUrl!),
                  icon: Icon(
                    _audioPlaying ? Icons.pause_circle : Icons.play_circle,
                    color: _publicDetailBlue,
                    size: 36,
                  ),
                ),
              ),
            ),
          ],
          if (item.body?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 18),
            SelectableText(item.body!, style: const TextStyle(fontSize: 16, height: 1.55)),
          ],
          if (_mediaError != null) ...[
            const SizedBox(height: 12),
            Text(_mediaError!, style: const TextStyle(color: Colors.redAccent)),
          ],
        ],
      ),
    );
  }
}
