import 'dart:async';

import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';
import 'winna_public_profile_screen.dart';

const _winnaFriendsBlue = Color(0xFF20BFFF);

class WinnaAddFriendsScreen extends StatefulWidget {
  const WinnaAddFriendsScreen({
    super.key,
    required this.profileService,
    required this.onRequireAuth,
  });

  final WinnaProfileService profileService;
  final Future<bool> Function() onRequireAuth;

  @override
  State<WinnaAddFriendsScreen> createState() => _WinnaAddFriendsScreenState();
}

class _WinnaAddFriendsScreenState extends State<WinnaAddFriendsScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _users = [];
  bool _loading = false;
  String? _error;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    setState(() {
      _query = query;
      _error = null;
      if (query.length < 2) {
        _users = [];
        _loading = false;
      } else {
        _loading = true;
      }
    });
    if (query.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(query));
  }

  Future<void> _search(String query) async {
    try {
      final users = await widget.profileService.searchProfiles(query);
      if (!mounted || _query != query) return;
      setState(() {
        _users = users;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || _query != query) return;
      setState(() {
        _users = [];
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _openProfile(String username) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WinnaPublicProfileScreen(
        profileService: widget.profileService,
        username: username,
        onRequireAuth: widget.onRequireAuth,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      title: const Text('Add Friends'),
    ),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: 'Search by username',
            prefixIcon: const Icon(Icons.search, color: _winnaFriendsBlue),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      _onSearchChanged('');
                    },
                    icon: const Icon(Icons.close),
                  ),
            filled: true,
            fillColor: const Color(0xFFF3F6FA),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: _winnaFriendsBlue))
            : _error != null
                ? _message(
                    icon: Icons.wifi_off_outlined,
                    title: 'Search unavailable',
                    detail: _error!,
                    action: TextButton(
                      onPressed: () => _search(_query),
                      child: const Text('Try again'),
                    ),
                  )
                : _query.length < 2
                    ? _message(
                        icon: Icons.person_search_outlined,
                        title: 'Find people on WINNA',
                        detail: 'Enter at least 2 characters of a username.',
                      )
                    : _users.isEmpty
                        ? _message(
                            icon: Icons.search_off,
                            title: 'No accounts found',
                            detail: 'Try another username.',
                          )
                        : ListView.separated(
                            itemCount: _users.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1, indent: 76),
                            itemBuilder: (context, index) {
                              final user = _users[index];
                              final name = user['displayName']?.toString().trim().isNotEmpty == true
                                  ? user['displayName'].toString()
                                  : 'WINNA user';
                              final username = user['username']?.toString() ?? '';
                              final avatarUrl = user['avatarUrl']?.toString() ?? '';
                              final initial = name.isEmpty
                                  ? 'W'
                                  : name.characters.first.toUpperCase();
                              return ListTile(
                                onTap: username.isEmpty ? null : () => _openProfile(username),
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFFE1F5FE),
                                  backgroundImage: avatarUrl.isEmpty ? null : NetworkImage(avatarUrl),
                                  child: avatarUrl.isEmpty
                                      ? Text(initial, style: const TextStyle(
                                          color: Color(0xFF075985),
                                          fontWeight: FontWeight.bold,
                                        ))
                                      : null,
                                ),
                                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: username.isEmpty ? null : Text('@$username'),
                                trailing: const Icon(Icons.chevron_right, color: Colors.black38),
                              );
                            },
                          ),
      ),
    ]),
  );

  Widget _message({
    required IconData icon,
    required String title,
    required String detail,
    Widget? action,
  }) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 48, color: _winnaFriendsBlue),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(detail, textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.black54)),
        if (action != null) action,
      ]),
    ),
  );
}
