import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/winna_stories_service.dart';
import '../../live/data/winna_live_service.dart';
import '../../live/presentation/winna_live_hub_screen.dart';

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

  List<List<Map<String, dynamic>>> get _storiesByAuthor {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final story in _stories) {
      final profile = story['profile'] is Map
          ? Map<String, dynamic>.from(story['profile'] as Map)
          : <String, dynamic>{};
      final authorId = (story['userId'] ?? story['authorId'] ??
              profile['id'] ?? profile['userId'] ?? profile['username'] ??
              profile['displayName'] ?? 'unknown')
          .toString();
      groups.putIfAbsent(authorId, () => <Map<String, dynamic>>[]).add(story);
    }
    return groups.values.toList(growable: false);
  }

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
              ..._storiesByAuthor.map((authorStories) {
                final firstStory = authorStories.first;
                final profile = firstStory['profile'] is Map
                    ? Map<String, dynamic>.from(firstStory['profile'] as Map)
                    : <String, dynamic>{};
                final name = (profile['displayName'] ?? profile['username'] ?? 'WINNA user').toString();
                final avatar = profile['avatarUrl']?.toString();
                final isLive = profile['isLive'] == true || firstStory['isLive'] == true;
                final hasUnseen = authorStories.any((story) => story['hasViewed'] != true);
                return SizedBox(
                  width: 78,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      if (isLive) {
                        final authorId = (firstStory['userId'] ??
                                firstStory['authorId'] ?? profile['id'] ??
                                profile['userId'] ?? '')
                            .toString();
                        final liveService = WinnaLiveService();
                        try {
                          final sessions = await liveService.fetchActive();
                          Map<String, dynamic>? liveSession;
                          for (final session in sessions) {
                            final sessionUserId = (session['userId'] ??
                                    session['creatorId'] ??
                                    (session['user'] is Map
                                        ? session['user']['id']
                                        : null))
                                ?.toString();
                            if (authorId.isNotEmpty && sessionUserId == authorId) {
                              liveSession = session;
                              break;
                            }
                          }
                          if (liveSession != null && mounted) {
                            final connection = await liveService.join(
                              liveSession['id'].toString(),
                            );
                            if (!mounted) return;
                            await Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => WinnaLiveRoomScreen(
                                connection: connection,
                                isHost: false,
                              ),
                            ));
                            if (mounted) await _load();
                            return;
                          }
                        } catch (_) {
                          // If the live session cannot be opened, retain Story access.
                        } finally {
                          await liveService.close();
                        }
                      }
                      if (!mounted) return;
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => WinnaStoryViewerScreen(
                          storyGroups: _storiesByAuthor,
                          initialGroupIndex: _storiesByAuthor.indexOf(authorStories),
                          initialStoryIndex: 0,
                        ),
                      ));
                      if (mounted) await _load();
                    },
                    child: Column(children: [
                      _WinnaStoryAvatar(
                        avatarUrl: avatar,
                        isLive: isLive,
                        hasUnseen: hasUnseen,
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
  const WinnaStoryViewerScreen({
    super.key,
    required this.storyGroups,
    this.initialGroupIndex = 0,
    this.initialStoryIndex = 0,
  });

  final List<List<Map<String, dynamic>>> storyGroups;
  final int initialGroupIndex;
  final int initialStoryIndex;

  @override
  State<WinnaStoryViewerScreen> createState() => _WinnaStoryViewerScreenState();
}

class _WinnaStoryViewerScreenState extends State<WinnaStoryViewerScreen> {
  static const Duration _photoDuration = Duration(seconds: 5);
  static const Duration _tickDuration = Duration(milliseconds: 100);

  VideoPlayerController? _video;
  final WinnaStoriesService _viewService = WinnaStoriesService();
  Timer? _timer;
  int _groupIndex = 0;
  int _storyIndex = 0;
  double _progress = 0;
  bool _videoFailed = false;
  bool _paused = false;

  List<Map<String, dynamic>> get _currentGroup => widget.storyGroups[_groupIndex];
  Map<String, dynamic> get _story => _currentGroup[_storyIndex];

  @override
  void initState() {
    super.initState();
    if (widget.storyGroups.isEmpty || widget.storyGroups.every((group) => group.isEmpty)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    _groupIndex = widget.initialGroupIndex.clamp(0, widget.storyGroups.length - 1).toInt();
    _storyIndex = widget.initialStoryIndex.clamp(0, _currentGroup.length - 1).toInt();
    _loadCurrentStory();
  }

  Future<void> _loadCurrentStory() async {
    _timer?.cancel();
    final storyId = _story['id']?.toString();
    if (storyId != null && storyId.isNotEmpty) {
      unawaited(_viewService.markViewed(storyId).catchError((_) {}));
    }
    final oldVideo = _video;
    _video = null;
    oldVideo?.dispose();
    _progress = 0;
    _videoFailed = false;
    _paused = false;

    final mime = _story['mimeType']?.toString() ?? '';
    final imageUrl = _story['mediaUrl']?.toString() ?? '';
    if (mime.startsWith('video/') && storyId != null && storyId.isNotEmpty) {
      if (mounted) setState(() {});
      try {
        final playback = await _viewService.createAuthorizedPlayback(storyId);
        if (!mounted || _story['id']?.toString() != storyId) return;
        final controller = VideoPlayerController.networkUrl(
          Uri.parse(playback['url'] as String),
          httpHeaders: Map<String, String>.from(playback['headers'] as Map),
        );
        _video = controller;
        await controller.initialize();
        if (!mounted || controller != _video) {
          await controller.dispose();
          return;
        }
        await controller.setLooping(false);
        await controller.play();
        setState(() {});
        _timer = Timer.periodic(_tickDuration, (_) {
          if (!mounted || controller != _video || !controller.value.isInitialized) return;
          final duration = controller.value.duration;
          final position = controller.value.position;
          if (duration.inMilliseconds > 0) {
            setState(() {
              _progress = (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0).toDouble();
            });
          }
          if (controller.value.hasError) {
            _videoFailed = true;
            _advance();
          } else if (duration.inMilliseconds > 0 && position >= duration) {
            _advance();
          }
        });
      } catch (_) {
        if (!mounted || _story['id']?.toString() != storyId) return;
        setState(() => _videoFailed = true);
        _timer = Timer(const Duration(seconds: 3), _advance);
      }
    } else {
      _timer = Timer.periodic(_tickDuration, (_) {
        if (!mounted || _paused) return;
        setState(() {
          _progress = (_progress + _tickDuration.inMilliseconds / _photoDuration.inMilliseconds)
              .clamp(0.0, 1.0).toDouble();
        });
        if (_progress >= 1) _advance();
      });
    }
    if (mounted) setState(() {});
  }

  void _advance() {
    if (!mounted) return;
    if (_storyIndex < _currentGroup.length - 1) {
      setState(() => _storyIndex++);
      _loadCurrentStory();
      return;
    }
    if (_groupIndex < widget.storyGroups.length - 1) {
      setState(() {
        _groupIndex++;
        _storyIndex = 0;
      });
      _loadCurrentStory();
      return;
    }
    Navigator.of(context).pop();
  }

  void _previous() {
    if (!mounted) return;
    if (_progress > 0.15) {
      _loadCurrentStory();
      return;
    }
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _loadCurrentStory();
      return;
    }
    if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _storyIndex = _currentGroup.length - 1;
      });
      _loadCurrentStory();
    }
  }

  Future<void> _showViewers() async {
    final storyId = _story['id']?.toString();
    if (storyId == null || storyId.isEmpty) return;
    final future = _viewService.fetchViewers(storyId);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.62,
          child: FutureBuilder<Map<String, dynamic>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator(color: _storiesBlue));
              }
              if (snapshot.hasError) {
                return Center(child: Text('Could not load viewers: ${snapshot.error}',
                  style: const TextStyle(color: Colors.black87)));
              }
              final data = snapshot.data ?? <String, dynamic>{};
              final viewers = (data['viewers'] as List? ?? const [])
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList();
              return Column(
                children: [
                  const SizedBox(height: 12),
                  Container(width: 38, height: 4,
                    decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(8))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                    child: Row(
                      children: [
                        const Icon(Icons.visibility_outlined, color: _storiesBlue),
                        const SizedBox(width: 9),
                        Text('${data['totalViews'] ?? viewers.length} views',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black)),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: viewers.isEmpty
                        ? const Center(child: Text('No views yet', style: TextStyle(color: Colors.black54)))
                        : ListView.separated(
                            itemCount: viewers.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, indent: 68),
                            itemBuilder: (context, index) {
                              final viewer = viewers[index];
                              final avatarUrl = viewer['avatarUrl']?.toString();
                              final username = viewer['username']?.toString() ?? '';
                              final viewedAt = DateTime.tryParse(viewer['viewedAt']?.toString() ?? '')?.toLocal();
                              final time = viewedAt == null ? '' :
                                  '${viewedAt.hour.toString().padLeft(2, '0')}:${viewedAt.minute.toString().padLeft(2, '0')}';
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                                      ? NetworkImage(avatarUrl) : null,
                                  child: avatarUrl == null || avatarUrl.isEmpty
                                      ? const Icon(Icons.person_outline) : null,
                                ),
                                title: Text(viewer['displayName']?.toString() ?? 'WINNA user',
                                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600)),
                                subtitle: Text(username.isEmpty ? 'WINNA account' : '@$username',
                                  style: const TextStyle(color: Colors.black54)),
                                trailing: Text(time, style: const TextStyle(color: Colors.black45, fontSize: 12)),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _togglePause() {
    if (!mounted) return;
    setState(() => _paused = !_paused);
    final video = _video;
    if (video != null && video.value.isInitialized) {
      if (_paused) {
        video.pause();
      } else {
        video.play();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _video?.dispose();
    _viewService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final story = _story;
    final mime = story['mimeType']?.toString() ?? '';
    final url = story['mediaUrl']?.toString() ?? '';
    final caption = story['caption']?.toString() ?? '';
    final profile = story['profile'] is Map
        ? Map<String, dynamic>.from(story['profile'] as Map)
        : <String, dynamic>{};
    final name = (profile['displayName'] ?? profile['username'] ?? 'WINNA user').toString();
    final avatar = profile['avatarUrl']?.toString();

    Widget media;
    if (mime.startsWith('video/')) {
      media = _videoFailed
          ? const Center(child: Text('Video could not be played.', style: TextStyle(color: Colors.white)))
          : _video?.value.isInitialized == true
              ? Center(child: AspectRatio(
                  aspectRatio: _video!.value.aspectRatio,
                  child: VideoPlayer(_video!),
                ))
              : const Center(child: CircularProgressIndicator(color: Colors.white));
    } else {
      media = url.isNotEmpty
          ? Center(child: Image.network(url, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Text('Image unavailable.', style: TextStyle(color: Colors.white))))
          : const Center(child: Text('Media unavailable.', style: TextStyle(color: Colors.white)));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(child: media),
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Row(
                children: List.generate(_currentGroup.length, (i) {
                  final value = i < _storyIndex ? 1.0 : i == _storyIndex ? _progress : 0.0;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: value,
                          minHeight: 3,
                          backgroundColor: Colors.white38,
                          valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Positioned(
              top: 24,
              left: 14,
              right: 10,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: Colors.white24,
                    backgroundImage: avatar != null && avatar.isNotEmpty ? NetworkImage(avatar) : null,
                    child: avatar == null || avatar.isEmpty
                        ? const Icon(Icons.person_outline, color: Colors.white, size: 19)
                        : null,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    onPressed: _togglePause,
                    color: Colors.white,
                    icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    color: Colors.white,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Positioned.fill(
              top: 70,
              bottom: caption.isEmpty ? 0 : 72,
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _previous,
                      onLongPressStart: (_) => _togglePause(),
                      onLongPressEnd: (_) => _togglePause(),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _advance,
                      onLongPressStart: (_) => _togglePause(),
                      onLongPressEnd: (_) => _togglePause(),
                    ),
                  ),
                ],
              ),
            ),
            if (story['isOwner'] == true)
              Positioned(
                left: 12,
                bottom: caption.isEmpty ? 14 : 64,
                child: TextButton.icon(
                  onPressed: _showViewers,
                  style: TextButton.styleFrom(foregroundColor: Colors.white,
                    backgroundColor: Colors.black45, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7)),
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: Text('${story['viewCount'] ?? 0} views'),
                ),
              ),
            if (caption.isNotEmpty)
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: Text(caption, style: const TextStyle(color: Colors.white, fontSize: 15)),
              ),
          ],
        ),
      ),
    );
  }
}


class _WinnaStoryAvatar extends StatelessWidget {
  const _WinnaStoryAvatar({
    required this.avatarUrl,
    required this.isLive,
    required this.hasUnseen,
  });

  final String? avatarUrl;
  final bool isLive;
  final bool hasUnseen;

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      backgroundColor: const Color(0xFFEAF7FD),
      backgroundImage: avatarUrl != null && avatarUrl!.isNotEmpty
          ? NetworkImage(avatarUrl!)
          : null,
      child: avatarUrl == null || avatarUrl!.isEmpty
          ? const Icon(Icons.person_outline, color: _storiesBlue, size: 28)
          : null,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 66,
          height: 66,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isLive
                ? const SweepGradient(colors: [
                    Color(0xFF20BFFF),
                    Color(0xFF8B5CF6),
                    Color(0xFF20BFFF),
                  ])
                : null,
            border: isLive
                ? null
                : Border.all(color: hasUnseen ? _storiesBlue : Colors.black26, width: 2.5),
          ),
          child: Container(
            padding: EdgeInsets.all(isLive ? 2 : 0),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            child: avatar,
          ),
        ),
        if (isLive)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}
