import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/winna_profile_service.dart';

const _detailBlue = Color(0xFF20BFFF);

class WinnaContentDetailScreen extends StatefulWidget {
  const WinnaContentDetailScreen({
    super.key,
    required this.profileService,
    required this.contentId,
  });

  final WinnaProfileService profileService;
  final String contentId;

  @override
  State<WinnaContentDetailScreen> createState() => _WinnaContentDetailScreenState();
}

class _WinnaContentDetailScreenState extends State<WinnaContentDetailScreen> {
  Map<String, dynamic>? _item;
  VideoPlayerController? _video;
  final AudioPlayer _audio = AudioPlayer();
  bool _loading = true;
  bool _audioPlaying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final item = await widget.profileService.fetchContentDetail(widget.contentId);
      final media = item['media'] is Map
          ? Map<String, dynamic>.from(item['media'] as Map)
          : <String, dynamic>{};
      final mediaUrl = (media['mediaUrl'] ?? media['url'])?.toString() ?? '';
      final type = item['type']?.toString() ?? '';
      VideoPlayerController? video;
      if (type == 'VIDEO' && mediaUrl.isNotEmpty) {
        video = VideoPlayerController.networkUrl(Uri.parse(mediaUrl));
        await video.initialize();
        video.setLooping(true);
      }
      if (!mounted) {
        await video?.dispose();
        return;
      }
      await _video?.dispose();
      setState(() {
        _item = item;
        _video = video;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _toggleAudio(String url) async {
    try {
      if (_audioPlaying) {
        await _audio.pause();
        if (mounted) setState(() => _audioPlaying = false);
      } else {
        await _audio.play(UrlSource(url));
        if (mounted) setState(() => _audioPlaying = true);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play audio: $error')),
        );
      }
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    _audio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Post')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _detailBlue))
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  ]),
                ))
              : _buildContent(_item!),
    );
  }

  Widget _buildContent(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'POST';
    final title = item['title']?.toString() ?? '';
    final body = item['body']?.toString() ?? '';
    final author = item['author'] is Map
        ? Map<String, dynamic>.from(item['author'] as Map)
        : <String, dynamic>{};
    final profile = author['profile'] is Map
        ? Map<String, dynamic>.from(author['profile'] as Map)
        : <String, dynamic>{};
    final media = item['media'] is Map
        ? Map<String, dynamic>.from(item['media'] as Map)
        : <String, dynamic>{};
    final mediaUrl = (media['mediaUrl'] ?? media['url'])?.toString() ?? '';
    final thumbnail = (media['thumbnailUrl'] ?? media['thumbnail_url'])?.toString() ?? '';
    final name = profile['displayName']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? '';
    final isVideo = type == 'VIDEO';
    final isAudio = type == 'AUDIO';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFE1F5FE),
            child: Icon(Icons.person, color: _detailBlue),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (username.isNotEmpty)
              Text('@$username', style: const TextStyle(color: Colors.black54, fontSize: 12)),
          ])),
          Text(type, style: const TextStyle(color: _detailBlue, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 18),
        if (title.isNotEmpty)
          Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        if (isVideo && _video != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: _video!.value.aspectRatio > 0 ? _video!.value.aspectRatio : 16 / 9,
              child: Stack(alignment: Alignment.center, children: [
                VideoPlayer(_video!),
                IconButton.filled(
                  onPressed: () => setState(() {
                    _video!.value.isPlaying ? _video!.pause() : _video!.play();
                  }),
                  iconSize: 34,
                  icon: Icon(_video!.value.isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                Positioned(
                  left: 8, right: 8, bottom: 4,
                  child: VideoProgressIndicator(_video!, allowScrubbing: true),
                ),
              ]),
            ),
          ),
        ] else if (!isAudio && mediaUrl.isNotEmpty) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              mediaUrl,
              width: double.infinity,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const SizedBox(
                height: 180,
                child: Center(child: Icon(Icons.broken_image_outlined, size: 42)),
              ),
            ),
          ),
        ] else if (thumbnail.isNotEmpty) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(thumbnail, width: double.infinity, fit: BoxFit.cover),
          ),
        ],
        if (isAudio && mediaUrl.isNotEmpty) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F9FD),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              const Icon(Icons.music_note, color: _detailBlue, size: 34),
              const SizedBox(width: 12),
              const Expanded(child: Text('Audio content')),
              IconButton.filled(
                onPressed: () => _toggleAudio(mediaUrl),
                icon: Icon(_audioPlaying ? Icons.pause : Icons.play_arrow),
              ),
            ]),
          ),
        ],
        if (body.isNotEmpty) ...[
          const SizedBox(height: 18),
          SelectableText(body, style: const TextStyle(fontSize: 16, height: 1.55)),
        ],
      ],
    );
  }
}
