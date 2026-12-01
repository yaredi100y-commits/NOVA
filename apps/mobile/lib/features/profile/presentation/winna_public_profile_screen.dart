import 'package:flutter/material.dart';
import '../data/winna_profile_service.dart';

const _publicBlue = Color(0xFF20BFFF);

class WinnaPublicProfileScreen extends StatefulWidget {
  const WinnaPublicProfileScreen({
    super.key,
    required this.profileService,
    required this.username,
  });

  final WinnaProfileService profileService;
  final String username;

  @override
  State<WinnaPublicProfileScreen> createState() => _WinnaPublicProfileScreenState();
}

class _WinnaPublicProfileScreenState extends State<WinnaPublicProfileScreen> {
  Map<String, dynamic>? _profile;
  String _followStatus = 'NONE';
  bool _loading = true;
  bool _actionBusy = false;
  String? _error;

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
      if (!mounted) return;
      setState(() { _profile = profile; _followStatus = status; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _followAction() async {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Profile')),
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

  Widget _buildProfile(Map<String, dynamic> profile) {
    final name = profile['displayName']?.toString() ?? 'WINNA user';
    final username = profile['username']?.toString() ?? widget.username;
    final bio = profile['bio']?.toString() ?? '';
    final avatar = profile['avatarUrl']?.toString() ?? '';
    final cover = profile['coverUrl']?.toString() ?? '';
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
          Positioned(left: 16, bottom: 12, child: CircleAvatar(
            radius: 42, backgroundColor: Colors.white,
            child: CircleAvatar(
              radius: 38, backgroundColor: const Color(0xFFE1F5FE),
              backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
              child: avatar.isEmpty ? const Icon(Icons.person, color: _publicBlue, size: 40) : null,
            ),
          )),
        ]),
      ),
      const SizedBox(height: 16),
      Text(name, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
      Text('@$username', style: const TextStyle(color: Colors.black54)),
      if (bio.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(bio, style: const TextStyle(fontSize: 14, height: 1.4)),
      ),
      const SizedBox(height: 16),
      if (!isSelf) SizedBox(
        height: 46,
        child: FilledButton(
          onPressed: _actionBusy || _followStatus == 'UNAVAILABLE' || _followStatus == 'PENDING' ? null : _followAction,
          style: FilledButton.styleFrom(
            backgroundColor: _followStatus == 'ACCEPTED' ? const Color(0xFFEAF7FC) : _publicBlue,
            foregroundColor: _followStatus == 'ACCEPTED' ? _publicBlue : Colors.white,
          ),
          child: _actionBusy ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2))
            : Text(buttonLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
      const SizedBox(height: 22),
      if (isPrivate && !canViewContent) const _PrivateProfileNotice()
      else const Center(child: Text('Profile content will appear here when available.',
        style: TextStyle(color: Colors.black54))),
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
