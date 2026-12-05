import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';

const _mutedBlue = Color(0xFF20BFFF);
const _mutedPanel = Color(0xFFF3F6FA);

class WinnaMutedAccountsScreen extends StatefulWidget {
  const WinnaMutedAccountsScreen({super.key, required this.profileService});

  final WinnaProfileService profileService;

  @override
  State<WinnaMutedAccountsScreen> createState() =>
      _WinnaMutedAccountsScreenState();
}

class _WinnaMutedAccountsScreenState extends State<WinnaMutedAccountsScreen> {
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  String? _error;
  final Set<String> _unmuting = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await widget.profileService.fetchMutedUsers();
      if (!mounted) return;
      setState(() {
        _users = users;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _unmute(Map<String, dynamic> user) async {
    final id = user['id']?.toString() ?? '';
    if (id.isEmpty || _unmuting.contains(id)) return;
    final name = _displayName(user);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unmute account?'),
        content: Text(
          '$name may appear in your feed and send notifications again, '
          'subject to your other privacy and notification settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Unmute'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _unmuting.add(id));
    try {
      await widget.profileService.unmuteUser(id);
      if (!mounted) return;
      setState(() {
        _users.removeWhere((entry) => entry['id']?.toString() == id);
        _unmuting.remove(id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name was unmuted.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _unmuting.remove(id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  String _displayName(Map<String, dynamic> user) {
    final name = user['displayName']?.toString().trim() ?? '';
    if (name.isNotEmpty) return name;
    final username = user['username']?.toString().trim() ?? '';
    return username.isNotEmpty ? '@$username' : 'WINNA user';
  }

  String _mutedDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Muted account';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return 'Muted on $day/$month/${local.year}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('Muted accounts')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cloud_off_outlined,
                              color: _mutedBlue, size: 38),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          TextButton(
                              onPressed: _load, child: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                : _users.isEmpty
                    ? RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 110),
                            Icon(Icons.volume_off_outlined,
                                size: 48, color: _mutedBlue),
                            SizedBox(height: 12),
                            Text('No muted accounts',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700)),
                            SizedBox(height: 6),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 36),
                              child: Text(
                                'Accounts you mute will appear here. Their posts and notifications are hidden from you. You can unmute them at any time.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.black54),
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _users.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final user = _users[index];
                            final username =
                                user['username']?.toString().trim() ?? '';
                            final id = user['id']?.toString() ?? '';
                            final busy = _unmuting.contains(id);
                            return Container(
                              decoration: BoxDecoration(
                                color: _mutedPanel,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFE1F5FE),
                                  child: Icon(Icons.person_outline,
                                      color: _mutedBlue),
                                ),
                                title: Text(
                                  _displayName(user),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  '${username.isNotEmpty ? '@$username · ' : ''}${_mutedDate(user['createdAt'])}',
                                  maxLines: 2,
                                ),
                                trailing: TextButton(
                                  onPressed:
                                      busy ? null : () => _unmute(user),
                                  child: busy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : const Text('Unmute'),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
      );
}
