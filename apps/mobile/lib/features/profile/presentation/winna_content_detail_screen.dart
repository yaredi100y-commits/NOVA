import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:nova_mobile/features/auth/data/winna_auth_service.dart';
import 'package:nova_mobile/features/feed/data/public_feed_service.dart';

import '../data/winna_profile_service.dart';

const _detailBlue = Color(0xFF20BFFF);

Future<void> showWinnaCommentsSheet({
  required BuildContext context,
  required WinnaProfileService profileService,
  required String contentId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _WinnaCommentsSheet(
      profileService: profileService,
      contentId: contentId,
    ),
  );
}

class WinnaContentDetailScreen extends StatefulWidget {
  const WinnaContentDetailScreen({
    super.key,
    required this.profileService,
    required this.contentId,
    this.openCommentsOnLoad = false,
    this.focusCommentId,
  });

  final WinnaProfileService profileService;
  final String contentId;
  final bool openCommentsOnLoad;
  final String? focusCommentId;

  @override
  State<WinnaContentDetailScreen> createState() => _WinnaContentDetailScreenState();
}

class _WinnaContentDetailScreenState extends State<WinnaContentDetailScreen> {
  Map<String, dynamic>? _item;
  VideoPlayerController? _video;
  final PublicFeedService _playbackService = PublicFeedService();
  final WinnaAuthService _authService = WinnaAuthService();
  final AudioPlayer _audio = AudioPlayer();
  bool _loading = true;
  bool _audioPlaying = false;
  String? _error;
  Map<String, dynamic> _engagement = {};
  String? _engagementError;
  bool _reactionBusy = false;
  bool _saveBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.openCommentsOnLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openComments();
      });
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final item = await widget.profileService.fetchContentDetail(widget.contentId);
      Map<String, dynamic> engagement = {};
      String? engagementError;
      try {
        engagement = await widget.profileService.fetchContentEngagement(widget.contentId);
      } catch (error) {
        engagementError = error.toString();
      }
      final media = item['media'] is Map
          ? Map<String, dynamic>.from(item['media'] as Map)
          : <String, dynamic>{};
      final mediaUrl = (media['mediaUrl'] ?? media['url'])?.toString() ?? '';
      final type = item['type']?.toString() ?? '';
      VideoPlayerController? video;
      if (type == 'VIDEO') {
        final accessToken = await _authService.accessToken();
        final playback = await _playbackService.createAuthorizedPlayback(
          contentId: widget.contentId,
          accessToken: accessToken,
        );
        video = VideoPlayerController.networkUrl(
          Uri.parse(playback.url),
          httpHeaders: playback.headers,
        );
        await video.initialize();
        await video.setLooping(true);
      }
      if (!mounted) {
        await video?.dispose();
        return;
      }
      await _video?.dispose();
      setState(() {
        _item = item;
        _engagement = engagement;
        _engagementError = engagementError;
        _video = video;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _toggleLike() async {
    if (_reactionBusy) return;
    final liked = _engagement['myReaction']?.toString() == 'LIKE';
    setState(() => _reactionBusy = true);
    try {
      if (liked) {
        await widget.profileService.unlikeContent(widget.contentId);
      } else {
        await widget.profileService.likeContent(widget.contentId);
      }
      final refreshed = await widget.profileService.fetchContentEngagement(widget.contentId);
      if (!mounted) return;
      setState(() => _engagement = refreshed);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update like: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _reactionBusy = false);
    }
  }

  Future<void> _toggleSaved() async {
    if (_saveBusy) return;
    final isSaved = _engagement['isSaved'] == true;
    setState(() => _saveBusy = true);
    try {
      if (isSaved) {
        await widget.profileService.removeSavedContent(widget.contentId);
      } else {
        await widget.profileService.saveContent(widget.contentId);
      }
      final refreshed = await widget.profileService.fetchContentEngagement(widget.contentId);
      if (!mounted) return;
      setState(() => _engagement = refreshed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isSaved ? 'Removed from Saved' : 'Saved to your collection')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update Saved: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saveBusy = false);
    }
  }

  Future<void> _shareContent(Map<String, dynamic> item) async {
    final title = item['title']?.toString() ?? '';
    final body = item['body']?.toString() ?? '';
    final text = [
      if (title.isNotEmpty) title,
      if (body.isNotEmpty) body,
      'Shared from WINNA',
      'Content ID: ${widget.contentId}',
    ].join('\n\n');
    await Share.share(text, subject: title.isEmpty ? 'WINNA content' : title);
  }

  Future<void> _openComments() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => _WinnaCommentsSheet(
        profileService: widget.profileService,
        contentId: widget.contentId,
        focusCommentId: widget.focusCommentId,
      ),
    );
    if (!mounted) return;
    try {
      final refreshed = await widget.profileService.fetchContentEngagement(widget.contentId);
      if (mounted) setState(() => _engagement = refreshed);
    } catch (_) {}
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
    _playbackService.close();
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
        if (_engagementError != null)
          TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Engagement unavailable — retry'),
          )
        else ...[
          const SizedBox(height: 20),
          const Divider(),
          Row(children: [
            Expanded(child: Text(
              '${(_engagement['totalReactions'] ?? 0)} reactions  ·  ${(_engagement['comments'] ?? 0)} comments',
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            )),
          ]),
          Row(children: [
            Expanded(child: TextButton.icon(
              onPressed: _reactionBusy ? null : _toggleLike,
              icon: Icon(
                _engagement['myReaction']?.toString() == 'LIKE'
                    ? Icons.favorite
                    : Icons.favorite_border,
                color: _engagement['myReaction']?.toString() == 'LIKE'
                    ? Colors.redAccent : Colors.black87,
              ),
              label: Text('Like (${(_engagement['reactions'] is Map ? (_engagement['reactions'] as Map)['LIKE'] : 0) ?? 0})'),
            )),
            Expanded(child: TextButton.icon(
              onPressed: _openComments,
              icon: const Icon(Icons.mode_comment_outlined),
              label: const Text('Comments'),
            )),
            Expanded(child: TextButton.icon(
              onPressed: () => _shareContent(item),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share'),
            )),
            Expanded(child: TextButton.icon(
              onPressed: _saveBusy ? null : _toggleSaved,
              icon: Icon(_engagement['isSaved'] == true ? Icons.bookmark : Icons.bookmark_border),
              label: Text(_engagement['isSaved'] == true ? 'Saved' : 'Save'),
            )),
          ]),
        ],
      ],
    );
  }
}


class _WinnaCommentsSheet extends StatefulWidget {
  const _WinnaCommentsSheet({
    required this.profileService,
    required this.contentId,
    this.focusCommentId,
  });

  final WinnaProfileService profileService;
  final String contentId;
  final String? focusCommentId;

  @override
  State<_WinnaCommentsSheet> createState() => _WinnaCommentsSheetState();
}

class _WinnaCommentsSheetState extends State<_WinnaCommentsSheet> {
  String _formatCommentTime(dynamic value) {
    if (value == null) return '';
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return '';
    final difference = DateTime.now().difference(parsed.toLocal());
    if (difference.isNegative || difference.inSeconds < 60) return 'now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m';
    if (difference.inHours < 24) return '${difference.inHours}h';
    if (difference.inDays < 7) return '${difference.inDays}d';
    return DateFormat('d MMM').format(parsed.toLocal());
  }

  final TextEditingController _controller = TextEditingController();
  final ScrollController _commentsScrollController = ScrollController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _nextCursor;
  bool _sending = false;
  String? _replyToCommentId;
  String? _replyToName;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final page = await widget.profileService.fetchContentCommentsPage(widget.contentId);
      if (!mounted) return;
      final comments = page['items'] as List<Map<String, dynamic>>;
      setState(() {
        _comments = comments;
        _nextCursor = page['nextCursor']?.toString();
        _hasMore = _nextCursor != null && _nextCursor!.isNotEmpty;
        _loading = false;
      });
      final focusId = widget.focusCommentId;
      if (focusId != null) {
        final index = comments.indexWhere((item) => item['id']?.toString() == focusId);
        if (index >= 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _commentsScrollController.hasClients) {
              _commentsScrollController.animateTo(
                (index * 92.0).clamp(0.0, _commentsScrollController.position.maxScrollExtent),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
              );
            }
          });
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _nextCursor == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.profileService.fetchContentCommentsPage(
        widget.contentId, cursor: _nextCursor,
      );
      if (!mounted) return;
      final more = page['items'] as List<Map<String, dynamic>>;
      final existingIds = _comments.map((item) => item['id']?.toString()).toSet();
      setState(() {
        _comments = [..._comments, ...more.where((item) => !existingIds.contains(item['id']?.toString()))];
        _nextCursor = page['nextCursor']?.toString();
        _hasMore = _nextCursor != null && _nextCursor!.isNotEmpty;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load more comments: $error')),
      );
    }
  }

  Future<void> _toggleCommentLike(Map<String, dynamic> comment) async {
    final id = comment['id']?.toString();
    if (id == null || id.isEmpty) return;
    final reactions = comment['reactions'] is List ? comment['reactions'] as List : const [];
    final liked = reactions.whereType<Map>().any((reaction) => reaction['type']?.toString() == 'LIKE');
    try {
      if (liked) {
        await widget.profileService.unlikeComment(id);
      } else {
        await widget.profileService.likeComment(id);
      }
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update comment reaction: $error')),
      );
    }
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final replyId = _replyToCommentId;
      if (replyId == null) {
        await widget.profileService.createContentComment(widget.contentId, body);
      } else {
        await widget.profileService.createCommentReply(replyId, body);
      }
      _controller.clear();
      if (mounted) setState(() { _replyToCommentId = null; _replyToName = null; });
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send comment: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _commentsScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SizedBox(
          height: (MediaQuery.of(context).size.height - bottomInset) * 0.72,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
              child: Column(children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD5DDE5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: Text(
                      'Comments${_comments.isEmpty ? '' : ' · ${_comments.length}'}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close comments',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ]),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: _detailBlue))
                  : _error != null
                      ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(_error!, textAlign: TextAlign.center),
                          TextButton(onPressed: _load, child: const Text('Retry')),
                        ]))
                      : _comments.isEmpty
                          ? Center(child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Container(
                                  width: 58,
                                  height: 58,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFEAF6FF),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.chat_bubble_outline, color: _detailBlue, size: 28),
                                ),
                                const SizedBox(height: 12),
                                const Text('Be the first to comment', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                const SizedBox(height: 4),
                                const Text('Start a conversation about this post.', textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.black54, fontSize: 13)),
                              ]),
                            ))
                          : ListView.separated(
                              controller: _commentsScrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: _comments.length + (_hasMore ? 1 : 0),
                              separatorBuilder: (_, __) => const Divider(height: 18),
                              itemBuilder: (context, index) {
                                if (index >= _comments.length) {
                                  return Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                      child: TextButton.icon(
                                        onPressed: _loadingMore ? null : _loadMore,
                                        icon: _loadingMore
                                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                            : const Icon(Icons.expand_more),
                                        label: Text(_loadingMore ? 'Loading…' : 'Load more comments'),
                                      ),
                                    ),
                                  );
                                }
                                final comment = _comments[index];
                                final author = comment['author'] is Map
                                    ? Map<String, dynamic>.from(comment['author'] as Map)
                                    : <String, dynamic>{};
                                final profile = author['profile'] is Map
                                    ? Map<String, dynamic>.from(author['profile'] as Map)
                                    : <String, dynamic>{};
                                final name = profile['displayName']?.toString() ??
                                    profile['username']?.toString() ?? 'WINNA user';
                                final isFocused = comment['id']?.toString() == widget.focusCommentId;
                                return Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: isFocused ? const Color(0xFFEAF6FF) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    border: isFocused ? Border.all(color: _detailBlue) : null,
                                  ),
                                  child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _formatCommentTime(comment['createdAt']),
                                          style: const TextStyle(fontSize: 11, color: Colors.black45),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(comment['body']?.toString() ?? ''),
                                    const SizedBox(height: 4),
                                    Row(mainAxisSize: MainAxisSize.min, children: [
                                      TextButton.icon(
                                        onPressed: () => _toggleCommentLike(comment),
                                        icon: Icon(
                                          (comment['reactions'] is List && (comment['reactions'] as List).whereType<Map>().any((reaction) => reaction['type']?.toString() == 'LIKE')) ? Icons.favorite : Icons.favorite_border,
                                          size: 16,
                                          color: (comment['reactions'] is List && (comment['reactions'] as List).whereType<Map>().any((reaction) => reaction['type']?.toString() == 'LIKE')) ? Colors.redAccent : Colors.black54,
                                        ),
                                        label: Text('${(comment['_count'] is Map ? (comment['_count'] as Map)['reactions'] : 0) ?? 0}'),
                                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                      ),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton(
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _replyToCommentId = comment['id']?.toString();
                                            _replyToName = name;
                                          });
                                        },
                                        child: const Text('Reply', style: TextStyle(fontSize: 12)),
                                      ),
                                      ),
                                    ]),
                                    if (comment['replies'] is List)
                                      ...((comment['replies'] as List).whereType<Map>().map((reply) {
                                        final replyAuthor = reply['author'] is Map
                                            ? Map<String, dynamic>.from(reply['author'] as Map)
                                            : <String, dynamic>{};
                                        final replyProfile = replyAuthor['profile'] is Map
                                            ? Map<String, dynamic>.from(replyAuthor['profile'] as Map)
                                            : <String, dynamic>{};
                                        final replyName = replyProfile['displayName']?.toString() ??
                                            replyProfile['username']?.toString() ?? 'WINNA user';
                                        return Padding(
                                          padding: const EdgeInsets.only(left: 18, top: 6),
                                          child: Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF3F6FA),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(replyName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                                    ),
                                                    const SizedBox(width: 7),
                                                    Text(
                                                      _formatCommentTime(reply['createdAt']),
                                                      style: const TextStyle(fontSize: 10, color: Colors.black45),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(reply['body']?.toString() ?? ''),
                                                const SizedBox(height: 3),
                                                Builder(builder: (context) {
                                                  final replyReactions = reply['reactions'] is List
                                                      ? reply['reactions'] as List
                                                      : const [];
                                                  final replyLiked = replyReactions.whereType<Map>()
                                                      .any((reaction) => reaction['type']?.toString() == 'LIKE');
                                                  final replyCount = reply['_count'] is Map
                                                      ? (reply['_count'] as Map)['reactions'] ?? 0
                                                      : 0;
                                                  return Align(
                                                    alignment: Alignment.centerLeft,
                                                    child: TextButton.icon(
                                                      onPressed: () => _toggleCommentLike(
                                                        Map<String, dynamic>.from(reply),
                                                      ),
                                                      icon: Icon(
                                                        replyLiked ? Icons.favorite : Icons.favorite_border,
                                                        size: 15,
                                                        color: replyLiked ? Colors.redAccent : Colors.black54,
                                                      ),
                                                      label: Text('$replyCount'),
                                                      style: TextButton.styleFrom(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                        minimumSize: Size.zero,
                                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                      ),
                                                    ),
                                                  );
                                                }),
                                              ],
                                            ),
                                          ),
                                        );
                                      })),
                                  ],
                                  ),
                                );
                              },
                            ),
            ),
            const Divider(height: 1),
            if (_replyToCommentId != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Row(children: [
                  Expanded(child: Text('Replying to ${_replyToName ?? 'comment'}', style: const TextStyle(color: _detailBlue, fontSize: 12))),
                  TextButton(onPressed: () => setState(() { _replyToCommentId = null; _replyToName = null; }), child: const Text('Cancel')),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(children: [
                Expanded(child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    hintText: _replyToName == null ? 'Write a comment…' : 'Replying to $_replyToName…',
                    counterText: '',
                    filled: true,
                    fillColor: const Color(0xFFF3F6FA),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: _detailBlue, width: 1.2),
                    ),
                  ),
                )),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
