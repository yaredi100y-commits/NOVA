import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../profile/data/winna_profile_service.dart';
import '../../profile/presentation/winna_content_detail_screen.dart';
import '../data/public_feed_service.dart';

const _homeActionBlue = Color(0xFF20BFFF);

class WinnaHomeFeedActions extends StatefulWidget {
  const WinnaHomeFeedActions({
    super.key,
    required this.item,
    required this.ensureSignedIn,
  });

  final PublicContentItem item;
  final Future<bool> Function() ensureSignedIn;

  @override
  State<WinnaHomeFeedActions> createState() => _WinnaHomeFeedActionsState();
}

class _WinnaHomeFeedActionsState extends State<WinnaHomeFeedActions> {
  late final WinnaProfileService _profileService;
  Map<String, dynamic> _engagement = {};
  bool _loading = false;
  bool _engagementLoaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _profileService = WinnaProfileService();
    // Engagement is loaded on demand, not once for every card in the feed.
  }

  @override
  void dispose() {
    _profileService.close();
    super.dispose();
  }

  Future<void> _loadEngagement() async {
    if (_loading || _engagementLoaded) return;
    if (mounted) setState(() => _loading = true);
    try {
      final value = await _profileService.fetchContentEngagement(widget.item.id);
      if (!mounted) return;
      setState(() {
        _engagement = value;
        _engagementLoaded = true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _authorize() async {
    final signedIn = await widget.ensureSignedIn();
    if (!mounted || !signedIn) return false;
    if (!_engagementLoaded) await _loadEngagement();
    return mounted && _engagementLoaded;
  }

  Future<void> _toggleLike() async {
    if (_busy || !await _authorize()) return;
    final liked = _engagement['myReaction']?.toString() == 'LIKE';
    setState(() => _busy = true);
    try {
      if (liked) {
        await _profileService.unlikeContent(widget.item.id);
      } else {
        await _profileService.likeContent(widget.item.id);
      }
      final updated = await _profileService.fetchContentEngagement(widget.item.id);
      if (mounted) setState(() => _engagement = updated);
    } catch (error) {
      _showError('Could not update your reaction', error);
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
        await _profileService.removeSavedContent(widget.item.id);
      } else {
        await _profileService.saveContent(widget.item.id);
      }
      final updated = await _profileService.fetchContentEngagement(widget.item.id);
      if (mounted) {
        setState(() => _engagement = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(saved ? 'Removed from Saved' : 'Saved to your collection')),
        );
      }
    } catch (error) {
      _showError('Could not update Saved', error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openComments() async {
    if (!await _authorize()) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaContentDetailScreen(
        profileService: _profileService,
        contentId: widget.item.id,
        onRequireAuth: widget.ensureSignedIn,
        openCommentsOnLoad: true,
      ),
    ));
    if (mounted) {
      setState(() {
        _engagementLoaded = false;
        _engagement = {};
      });
      await _loadEngagement();
    }
  }

  Future<void> _share() async {
    final title = widget.item.title?.trim() ?? '';
    final body = widget.item.body?.trim() ?? '';
    final message = [
      if (title.isNotEmpty) title,
      if (body.isNotEmpty) body,
      'Shared from WINNA',
      'Content ID: ${widget.item.id}',
    ].join('\n\n');
    try {
      await Share.share(message, subject: title.isEmpty ? 'WINNA content' : title);
    } catch (error) {
      _showError('Could not open sharing options', error);
    }
  }

  void _showError(String heading, Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$heading: $error')),
    );
  }

  int _count(String key) => int.tryParse(_engagement[key]?.toString() ?? '') ?? 0;

  Widget _action({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
    bool showCount = false,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: active ? _homeActionBlue : const Color(0xFF536273)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  showCount ? '$label ${_count(label == 'Like' ? 'totalReactions' : 'comments')}' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? _homeActionBlue : const Color(0xFF536273),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final liked = _engagement['myReaction']?.toString() == 'LIKE';
    final saved = _engagement['isSaved'] == true;
    return Column(
      children: [
        const Divider(height: 1, color: Color(0xFFE5EBF0)),
        Row(
          children: [
            _action(
              icon: liked ? Icons.thumb_up_alt : Icons.thumb_up_alt_outlined,
              label: 'Like',
              active: liked,
              showCount: _engagementLoaded,
              onTap: _toggleLike,
            ),
            _action(
              icon: Icons.mode_comment_outlined,
              label: 'Comment',
              showCount: _engagementLoaded,
              onTap: _openComments,
            ),
            _action(
              icon: Icons.share_outlined,
              label: 'Share',
              onTap: _share,
            ),
            _action(
              icon: saved ? Icons.bookmark : Icons.bookmark_border,
              label: 'Save',
              active: saved,
              onTap: _toggleSave,
            ),
          ],
        ),
      ],
    );
  }
}
