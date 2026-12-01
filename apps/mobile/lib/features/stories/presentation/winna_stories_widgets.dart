import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/winna_stories_service.dart';

const _storiesBlue = Color(0xFF20BFFF);

class WinnaStoriesStrip extends StatefulWidget {
  const WinnaStoriesStrip({super.key, required this.onAddStory});
  final Future<void> Function() onAddStory;

  @override
  State<WinnaStoriesStrip> createState() => _WinnaStoriesStripState();
}

class _WinnaStoriesStripState extends State<WinnaStoriesStrip> {
  late final WinnaStoriesService _service;
  List<Map<String, dynamic>> _stories = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = WinnaStoriesService();
    _load();
  }

  Future<void> _load() async {
    try {
      final stories = await _service.fetchFeed();
      if (!mounted) return;
      setState(() {
        _stories = stories;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _add() async {
    await widget.onAddStory();
    if (mounted) await _load();
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Stories', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const Text('Share a moment', style: TextStyle(color: Colors.black45, fontSize: 12)),
        ],
      ),
      const SizedBox(height: 13),
      SizedBox(
        height: 106,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            SizedBox(
              width: 76,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _add,
                child: Column(children: [
                  Stack(alignment: Alignment.center, children: [
                    Container(
                      width: 66, height: 66, padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _storiesBlue, width: 2)),
                      child: const CircleAvatar(
                        backgroundColor: Color(0xFFEAF7FD),
                        child: Icon(Icons.person_outline, color: _storiesBlue, size: 30),
                      ),
                    ),
                    Positioned(right: 0, bottom: 0, child: Container(
                      width: 24, height: 24,
                      decoration: const BoxDecoration(color: _storiesBlue, shape: BoxShape.circle,
                        border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2))),
                      child: const Icon(Icons.add, color: Colors.white, size: 17),
                    )),
                  ]),
                  const SizedBox(height: 7),
                  const Text('Your story', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
            if (_loading)
              const SizedBox(width: 72, child: Center(child: SizedBox(width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))))
            else if (_error != null && _stories.isEmpty)
              SizedBox(width: 210, child: InkWell(
                onTap: _load,
                child: const Center(child: Text('Stories unavailable · Tap to retry',
                  style: TextStyle(color: Colors.black45, fontSize: 12))),
              ))
            else if (_stories.isEmpty)
              const SizedBox(width: 210, child: Padding(
                padding: EdgeInsets.only(top: 12, left: 4),
                child: Text('Stories from people you follow will appear here.',
                  style: TextStyle(color: Colors.black45, fontSize: 12)),
              ))
            else
              ..._stories.map((story) {
                final profile = story['profile'] is Map
                    ? Map<String, dynamic>.from(story['profile'] as Map)
                    : <String, dynamic>{};
                final name = (profile['displayName'] ?? profile['username'] ?? 'WINNA user').toString();
                final avatar = profile['avatarUrl']?.toString();
                return SizedBox(
                  width: 78,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => WinnaStoryViewerScreen(story: story),
                    )),
                    child: Column(children: [
                      Container(
                        width: 66, height: 66, padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _storiesBlue, width: 2.5)),
                        child: CircleAvatar(
                          backgroundColor: const Color(0xFFEAF7FD),
                          backgroundImage: avatar != null && avatar.isNotEmpty ? NetworkImage(avatar) : null,
                          child: avatar == null || avatar.isEmpty
                              ? const Icon(Icons.person_outline, color: _storiesBlue, size: 28)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                );
              }),
          ],
        ),
      ),
    ],
  );
}

class WinnaStoryComposerScreen extends StatefulWidget {
  const WinnaStoryComposerScreen({super.key});
  @override
  State<WinnaStoryComposerScreen> createState() => _WinnaStoryComposerScreenState();
}

class _WinnaStoryComposerScreenState extends State<WinnaStoryComposerScreen> {
  final _caption = TextEditingController();
  final _service = WinnaStoriesService();
  String _expiry = 'ONE_DAY';
  File? _file;
  String? _filename;
  bool _publishing = false;
  double? _uploadProgress;
  String _uploadStage = 'Preparing upload…';
  String? _error;

  Future<void> _chooseMedia() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'mp4', 'webm'],
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.single.path == null) return;
      setState(() {
        _file = File(result.files.single.path!);
        _filename = result.files.single.name;
        _error = null;
      });
    } catch (error) {
      setState(() => _error = error.toString());
    }
  }

  Future<void> _publish() async {
    final file = _file;
    if (file == null) {
      setState(() => _error = 'Choose a photo or video first.');
      return;
    }
    setState(() { _publishing = true; _uploadProgress = 0; _uploadStage = 'Preparing upload…'; _error = null; });
    try {
      await _service.publishStory(
        file: file,
        expiry: _expiry,
        caption: _caption.text,
        onProgress: (progress, stage) {
          if (!mounted) return;
          setState(() {
            _uploadProgress = progress;
            _uploadStage = stage;
          });
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() { _publishing = false; _uploadProgress = null; });
    }
  }

  @override
  void dispose() {
    _caption.dispose();
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create Story')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      InkWell(
        onTap: _publishing ? null : _chooseMedia,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 190,
          decoration: BoxDecoration(color: const Color(0xFFF3F6FA), borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0))),
          child: _file == null
              ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.add_photo_alternate_outlined, color: _storiesBlue, size: 42),
                  SizedBox(height: 10),
                  Text('Choose a photo or video', style: TextStyle(fontWeight: FontWeight.w600)),
                  SizedBox(height: 4),
                  Text('JPG, PNG, WEBP, MP4 or WEBM', style: TextStyle(color: Colors.black54, fontSize: 12)),
                ])
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(_filename?.toLowerCase().endsWith('.mp4') == true ||
                          _filename?.toLowerCase().endsWith('.webm') == true
                      ? Icons.videocam_outlined : Icons.image_outlined,
                    color: _storiesBlue, size: 42),
                  const SizedBox(height: 10),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(_filename ?? 'Selected media', textAlign: TextAlign.center,
                      maxLines: 2, overflow: TextOverflow.ellipsis)),
                  TextButton(onPressed: _chooseMedia, child: const Text('Change media')),
                ]),
        ),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _caption, maxLength: 500, maxLines: 3,
        decoration: const InputDecoration(labelText: 'Caption (optional)', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 10),
      const Text('Story duration', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      RadioListTile<String>(value: 'ONE_DAY', groupValue: _expiry,
        onChanged: _publishing ? null : (value) => setState(() => _expiry = value!),
        title: const Text('1 day')),
      RadioListTile<String>(value: 'THREE_DAYS', groupValue: _expiry,
        onChanged: _publishing ? null : (value) => setState(() => _expiry = value!),
        title: const Text('3 days')),
      RadioListTile<String>(value: 'ONE_WEEK', groupValue: _expiry,
        onChanged: _publishing ? null : (value) => setState(() => _expiry = value!),
        title: const Text('1 week')),
      if (_publishing) ...[
        const SizedBox(height: 14),
        Center(
          child: SizedBox(
            width: 94,
            height: 94,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: _uploadProgress,
                    strokeWidth: 8,
                    strokeCap: StrokeCap.round,
                    backgroundColor: const Color(0xFFE5E7EB),
                    valueColor: const AlwaysStoppedAnimation<Color>(_storiesBlue),
                  ),
                ),
                Text(
                  _uploadProgress == null
                      ? '…'
                      : '${(_uploadProgress! * 100).round()}%',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            _uploadStage,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black54),
          ),
        ),
        const SizedBox(height: 14),
      ],
      if (_error != null) Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(_error!, style: const TextStyle(color: Colors.red)),
      ),
      FilledButton.icon(
        onPressed: _publishing ? null : _publish,
        icon: _publishing
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.send),
        label: Text(_publishing ? 'Uploading and processing…' : 'Publish Story'),
        style: FilledButton.styleFrom(backgroundColor: _storiesBlue, foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14)),
      ),
      const SizedBox(height: 8),
      const Text('Your Story becomes visible after the media passes WINNA security and processing checks.',
        textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12)),
    ]),
  );
}

class WinnaStoryViewerScreen extends StatefulWidget {
  const WinnaStoryViewerScreen({super.key, required this.story});
  final Map<String, dynamic> story;
  @override
  State<WinnaStoryViewerScreen> createState() => _WinnaStoryViewerScreenState();
}

class _WinnaStoryViewerScreenState extends State<WinnaStoryViewerScreen> {
  VideoPlayerController? _video;
  bool _videoFailed = false;

  @override
  void initState() {
    super.initState();
    final mime = widget.story['mimeType']?.toString() ?? '';
    final url = widget.story['mediaUrl']?.toString() ?? '';
    if (mime.startsWith('video/') && url.isNotEmpty) {
      _video = VideoPlayerController.networkUrl(Uri.parse(url))
        ..initialize().then((_) {
          if (!mounted) return;
          setState(() {});
          _video?.setLooping(true);
          _video?.play();
        }).catchError((_) {
          if (mounted) setState(() => _videoFailed = true);
        });
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mime = widget.story['mimeType']?.toString() ?? '';
    final url = widget.story['mediaUrl']?.toString() ?? '';
    final caption = widget.story['caption']?.toString() ?? '';
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white,
        title: const Text('Story'), actions: [
          IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        ]),
      body: Center(child: mime.startsWith('video/')
          ? (_videoFailed
              ? const Text('Video could not be played.', style: TextStyle(color: Colors.white))
              : _video?.value.isInitialized == true
                  ? AspectRatio(aspectRatio: _video!.value.aspectRatio,
                      child: VideoPlayer(_video!))
                  : const CircularProgressIndicator(color: Colors.white))
          : url.isNotEmpty
              ? Image.network(url, fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Text('Image unavailable.', style: TextStyle(color: Colors.white)))
              : const Text('Media unavailable.', style: TextStyle(color: Colors.white))),
      bottomNavigationBar: caption.isEmpty ? null : Container(
        color: Colors.black, padding: const EdgeInsets.all(18),
        child: Text(caption, style: const TextStyle(color: Colors.white)),
      ),
    );
  }
}
