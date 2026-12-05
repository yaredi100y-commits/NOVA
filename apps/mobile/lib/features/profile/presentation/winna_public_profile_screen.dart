import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/winna_profile_service.dart';
import 'winna_follow_list_screen.dart';
import 'winna_content_detail_screen.dart';

const _publicBlue = Color(0xFF20BFFF);

class WinnaPublicProfileScreen extends StatefulWidget {
  const WinnaPublicProfileScreen({
    super.key,
    required this.profileService,
    required this.username,
    required this.onRequireAuth,
  });

  final WinnaProfileService profileService;
  final String username;
  final Future<bool> Function() onRequireAuth;

  @override
  State<WinnaPublicProfileScreen> createState() => _WinnaPublicProfileScreenState();
}

class _WinnaPublicProfileScreenState extends State<WinnaPublicProfileScreen> {
  Map<String, dynamic>? _profile;
  String _followStatus = 'NONE';
  bool _loading = true;
  bool _actionBusy = false;
  String? _error;
  List<Map<String, dynamic>> _content = [];
  String? _contentError;
  Map<String, dynamic> _stats = {};
  String? _statsError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final profile = await widget.profileService.fetchPublicProfile(widget.username);
      final userId = profile['userId']?.toString() ?? '';
      var status = 'NONE';
      if (userId.isNotEmpty) {
        final value = await widget.profileService.fetchFollowStatus(userId);
        status = value['status']?.toString() ?? 'NONE';
      }
      final canViewContent = profile['canViewContent'] == true;
      List<Map<String, dynamic>> content = [];
      String? contentError;
      Map<String, dynamic> stats = {};
      String? statsError;
      if (userId.isNotEmpty && canViewContent) {
        try {
          content = await widget.profileService.fetchPublicProfileContent(userId);
        } catch (error) {
          contentError = error.toString();
        }
        try {
          stats = await widget.profileService.fetchPublicProfileStats(widget.username);
        } catch (error) {
          statsError = error.toString();
        }
      }
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _followStatus = status;
        _content = content;
        _contentError = contentError;
        _stats = stats;
        _statsError = statsError;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _shareProfile() async {
    final profile = _profile;
    if (profile == null) return;
    final name = profile['displayName']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? widget.username;
    try {
      await Share.share('$name (@$username) on WINNA');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share profile: $error')),
        );
      }
    }
  }

  Future<void> _followAction() async {
    if (!await widget.onRequireAuth() || !mounted) return;
    final profile = _profile;
    final userId = profile?['userId']?.toString() ?? '';
    if (userId.isEmpty || _actionBusy) return;
    setState(() => _actionBusy = true);
    try {
      final result = _followStatus == 'ACCEPTED'
          ? await widget.profileService.unfollowUser(userId)
          : await widget.profileService.followUser(userId);
      if (!mounted) return;
      final status = result['status']?.toString();
      setState(() {
        _followStatus = status ?? (_followStatus == 'ACCEPTED' ? 'CANCELED' : 'ACCEPTED');
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_followStatus == 'PENDING' ? 'Follow request sent' :
          _followStatus == 'ACCEPTED' ? 'You are now following this profile' :
          'Follow relationship updated'),
      ));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _handleProfileAction(String action) async {
    final profile = _profile;
    final userId = profile?['userId']?.toString() ?? '';
    if (profile == null || userId.isEmpty || _followStatus == 'SELF') return;
    if (!await widget.onRequireAuth() || !mounted) return;

    if (action == 'share') {
      await _shareProfile();
      return;
    }
    if (action == 'mute') {
      final name = profile['displayName']?.toString() ?? 'this account';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Mute this account?'),
          content: Text('Posts and notifications from $name will be hidden from your WINNA feed and inbox. You can unmute this account later.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Mute')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await widget.profileService.muteUser(userId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account muted.')),
        );
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
      return;
    }
    if (action == 'block') {
      final name = profile['displayName']?.toString() ?? 'this account';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Block this account?'),
          content: Text('$name will no longer be able to interact with you on WINNA. Your follow relationship will be removed.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Block')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await widget.profileService.blockUser(userId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account blocked.')),
        );
        Navigator.of(context).pop();
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
      return;
    }
    if (action == 'report') {
      final reason = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: Wrap(children: [
            const ListTile(title: Text('Report account', style: TextStyle(fontWeight: FontWeight.bold))),
            for (final entry in const [
              ('SPAM', 'Spam or misleading'),
              ('HARASSMENT', 'Harassment or bullying'),
              ('IMPERSONATION', 'Impersonation'),
              ('SCAM_OR_FRAUD', 'Scam or fraud'),
              ('OTHER', 'Something else'),
            ])
              ListTile(title: Text(entry.$2), onTap: () => Navigator.pop(context, entry.$1)),
          ]),
        ),
      );
      if (reason == null || !mounted) return;
      try {
        await widget.profileService.reportUser(userId, reason: reason);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report submitted. Thank you.')),
        );
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          if (_profile != null && _followStatus != 'SELF')
            PopupMenuButton<String>(
              tooltip: 'Profile options',
              onSelected: _handleProfileAction,
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'share', child: ListTile(
                  contentPadding: EdgeInsets.zero, leading: Icon(Icons.share_outlined),
                  title: Text('Share profile'),
                )),
                PopupMenuItem(value: 'mute', child: ListTile(
                  contentPadding: EdgeInsets.zero, leading: Icon(Icons.volume_off_outlined),
                  title: Text('Mute account'),
                )),
                PopupMenuItem(value: 'report', child: ListTile(
                  contentPadding: EdgeInsets.zero, leading: Icon(Icons.flag_outlined),
                  title: Text('Report account'),
                )),
                PopupMenuItem(value: 'block', child: ListTile(
                  contentPadding: EdgeInsets.zero, leading: Icon(Icons.block_outlined),
                  title: Text('Block account'),
                )),
              ],
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _publicBlue))
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                  ]),
                ))
              : _buildProfile(_profile!),
    );
  }

  Widget _statItem(String label, String key, {bool navigable = false}) {
    final raw = _stats[key];
    final value = raw is num ? raw.toString() : '0';
    return Expanded(
      child: InkWell(
        onTap: !navigable ? null : () async {
          if (!await widget.onRequireAuth() || !mounted) return;
          final userId = _profile?['userId']?.toString() ?? '';
          if (userId.isEmpty) return;
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => WinnaFollowListScreen(
              profileService: widget.profileService,
              userId: userId,
              relation: key,
              onRequireAuth: widget.onRequireAuth,
            ),
          ));
        },
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87)),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(
              fontSize: 11,
              color: navigable ? _publicBlue : Colors.black54,
              fontWeight: navigable ? FontWeight.w600 : FontWeight.normal,
            )),
          ]),
        ),
      ),
    );
  }

  Widget _profileStats() {
    if (_statsError != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Statistics unavailable — retry'),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 14),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(children: [
        _statItem('Posts', 'posts'),
        _statItem('Clips', 'clips'),
        _statItem('Followers', 'followers', navigable: true),
        _statItem('Following', 'following', navigable: true),
        _statItem('Likes', 'likes'),
      ]),
    );
  }

  Widget _contentCard(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'POST';
    final title = item['title']?.toString() ?? '';
    final body = item['body']?.toString() ?? '';
    final media = item['media'] is Map
        ? Map<String, dynamic>.from(item['media'] as Map) : <String, dynamic>{};
    final thumbnail = media['thumbnailUrl']?.toString() ?? '';
    final isVideo = type == 'VIDEO';
    final isAudio = type == 'AUDIO';
    final heading = title.isNotEmpty ? title : type[0] + type.substring(1).toLowerCase();
    return InkWell(
      onTap: () {
        final contentId = item['id']?.toString() ?? '';
        if (contentId.isEmpty) return;
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => WinnaContentDetailScreen(
            profileService: widget.profileService,
            contentId: contentId,
            onRequireAuth: widget.onRequireAuth,
          ),
        ));
      },
      borderRadius: BorderRadius.circular(14),
      child: Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: const Color(0xFFF7FAFC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(isVideo ? Icons.play_circle_outline : isAudio ? Icons.music_note : Icons.article_outlined,
              color: _publicBlue),
            const SizedBox(width: 8),
            Expanded(child: Text(heading, style: const TextStyle(fontWeight: FontWeight.w700))),
            Text(type, style: const TextStyle(color: Colors.black45, fontSize: 11)),
          ]),
          if (thumbnail.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(borderRadius: BorderRadius.circular(10),
              child: Image.network(thumbnail, height: 170, width: double.infinity, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink())),
          ],
          if (body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(body, maxLines: 5, overflow: TextOverflow.ellipsis),
          ],
        ]),
      ),
      ),
    );
  }

  Widget _buildProfile(Map<String, dynamic> profile) {
    final name = profile['displayName']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? widget.username;
    final bio = profile['bio']?.toString() ?? '';
    final avatar = profile['avatarUrl']?.toString() ?? '';
    final cover = profile['coverUrl']?.toString() ?? '';
    final isOnline = profile['isOnline'] == true;
    final isPrivate = profile['isPrivate'] == true;
    final canViewContent = profile['canViewContent'] == true;
    final isSelf = _followStatus == 'SELF';
    final buttonLabel = switch (_followStatus) {
      'ACCEPTED' => 'Following',
      'PENDING' => 'Requested',
      'SELF' => 'Your profile',
      'UNAVAILABLE' => 'Unavailable',
      _ => 'Follow',
    };
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          Container(
            height: 160,
            width: double.infinity,
            color: const Color(0xFFE7F6FD),
            child: cover.isNotEmpty ? Image.network(cover, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Icon(Icons.landscape_outlined, color: _publicBlue, size: 46))
              : const Center(child: Icon(Icons.landscape_outlined, color: _publicBlue, size: 46)),
          ),
          Positioned(
            left: 16,
            bottom: 12,
            child: Stack(clipBehavior: Clip.none, children: [
              CircleAvatar(
                radius: 42,
                backgroundColor: Colors.white,
                child: CircleAvatar(
                  radius: 38,
                  backgroundColor: const Color(0xFFE1F5FE),
                  backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
                  child: avatar.isEmpty
                      ? const Icon(Icons.person, color: _publicBlue, size: 40)
                      : null,
                ),
              ),
              if (isOnline) Positioned(right: 0, bottom: 1, child: Container(
                width: 15, height: 15,
                decoration: BoxDecoration(color: const Color(0xFF22C55E), shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2)),
              )),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      Row(children: [
        Flexible(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
        ),
        if (profile['isVerified'] == true) ...[
          const SizedBox(width: 6),
          const Icon(Icons.verified, color: _publicBlue, size: 19),
        ],
      ]),
      Text('@$username', style: const TextStyle(color: Colors.black54, fontSize: 13)),
      if (bio.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(bio, style: const TextStyle(fontSize: 14, height: 1.4)),
      ),
      if (!isPrivate || canViewContent) _profileStats(),
      const SizedBox(height: 16),
      if (!isSelf) Row(children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: _actionBusy || _followStatus == 'UNAVAILABLE' || _followStatus == 'PENDING' ? null : _followAction,
              style: FilledButton.styleFrom(
                backgroundColor: _followStatus == 'ACCEPTED' ? const Color(0xFFEAF7FC) : _publicBlue,
                foregroundColor: _followStatus == 'ACCEPTED' ? _publicBlue : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _actionBusy ? const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
                : Text(buttonLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: 44,
          width: 48,
          child: OutlinedButton(
            onPressed: _shareProfile,
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              side: BorderSide(color: Colors.grey.shade300),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Icon(Icons.share_outlined, color: _publicBlue, size: 20),
          ),
        ),
      ]),
      const SizedBox(height: 22),
      if (isPrivate && !canViewContent)
        const _PrivateProfileNotice()
      else ...[
        const Text('Posts & Clips', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        if (_contentError != null)
          Column(children: [
            Text(_contentError!, style: const TextStyle(color: Colors.redAccent)),
            TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Retry')),
          ])
        else if (_content.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 34),
            child: Center(child: Text('No published posts or clips yet.',
              style: TextStyle(color: Colors.black54))),
          )
        else
          ..._content.map(_contentCard),
      ],
    ]);
  }
}

class _PrivateProfileNotice extends StatelessWidget {
  const _PrivateProfileNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F9FC),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Column(children: [
      Icon(Icons.lock_outline, color: _publicBlue, size: 36),
      SizedBox(height: 10),
      Text('This account is private', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      SizedBox(height: 5),
      Text('Follow this account and wait for approval to view its content.',
        textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
    ]),
  );
}
