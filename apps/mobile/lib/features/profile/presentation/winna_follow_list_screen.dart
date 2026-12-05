import 'package:flutter/material.dart';
import '../data/winna_profile_service.dart';
import 'winna_public_profile_screen.dart';

const _winnaFollowBlue = Color(0xFF20BFFF);

class WinnaFollowListScreen extends StatefulWidget {
  const WinnaFollowListScreen({
    super.key,
    required this.profileService,
    required this.userId,
    required this.relation,
    required this.onRequireAuth,
  });

  final WinnaProfileService profileService;
  final String userId;
  final String relation;
  final Future<bool> Function() onRequireAuth;

  @override
  State<WinnaFollowListScreen> createState() => _WinnaFollowListScreenState();
}

class _WinnaFollowListScreenState extends State<WinnaFollowListScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  String get _title => widget.relation == 'followers' ? 'Followers' : 'Following';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => widget.profileService.fetchFollowUsers(
    userId: widget.userId,
    relation: widget.relation,
  );

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: Text(_title)),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _winnaFollowBlue));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.people_outline, color: _winnaFollowBlue, size: 42),
                const SizedBox(height: 12),
                Text(snapshot.error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _future = _load()),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ]),
            ),
          );
        }
        final users = snapshot.data ?? const <Map<String, dynamic>>[];
        if (users.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              const SizedBox(height: 150),
              Icon(widget.relation == 'followers' ? Icons.group_outlined : Icons.person_add_alt_1_outlined,
                size: 52, color: _winnaFollowBlue),
              const SizedBox(height: 14),
              Center(child: Text('No ${_title.toLowerCase()} yet',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
            ]),
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: users.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
            itemBuilder: (context, index) {
              final user = users[index];
              final profile = user['profile'] is Map
                  ? Map<String, dynamic>.from(user['profile'] as Map)
                  : <String, dynamic>{};
              final name = profile['displayName']?.toString().trim().isNotEmpty == true
                  ? profile['displayName'].toString()
                  : 'WINNA user';
              final username = profile['username']?.toString() ?? '';
              final initial = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'W';
              return ListTile(
                onTap: username.isEmpty ? null : () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => WinnaPublicProfileScreen(
                      profileService: widget.profileService,
                      username: username,
                      onRequireAuth: widget.onRequireAuth,
                    ),
                  ));
                  if (mounted) await _refresh();
                },
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFE1F5FE),
                  child: Text(initial, style: const TextStyle(color: Color(0xFF075985), fontWeight: FontWeight.bold)),
                ),
                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: username.isEmpty ? null : Text('@$username'),
              );
            },
          ),
        );
      },
    ),
  );
}
