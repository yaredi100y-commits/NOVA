import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';

const _blockedBlue = Color(0xFF20BFFF);
const _blockedPanel = Color(0xFFF3F6FA);

class WinnaBlockedAccountsScreen extends StatefulWidget {
  const WinnaBlockedAccountsScreen({super.key, required this.profileService});

  final WinnaProfileService profileService;

  @override
  State<WinnaBlockedAccountsScreen> createState() =>
      _WinnaBlockedAccountsScreenState();
}

class _WinnaBlockedAccountsScreenState
    extends State<WinnaBlockedAccountsScreen> {
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  String? _error;
  final Set<String> _unblocking = {};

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
      final users = await widget.profileService.fetchBlockedUsers();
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

  Future<void> _unblock(Map<String, dynamic> user) async {
    final id = user['id']?.toString() ?? '';
    if (id.isEmpty || _unblocking.contains(id)) return;
    final name = _displayName(user);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unblock account?'),
        content: Text(
          '$name will be able to find your profile and interact with you '
          'according to your privacy settings. Previous follows will not be restored.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Unblock'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _unblocking.add(id));
    try {
      await widget.profileService.unblockUser(id);
      if (!mounted) return;
      setState(() {
        _users.removeWhere((entry) => entry['id']?.toString() == id);
        _unblocking.remove(id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name was unblocked.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _unblocking.remove(id));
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

  String _blockedDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Blocked account';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return 'Blocked on $day/$month/${local.year}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('Blocked accounts')),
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
                              color: _blockedBlue, size: 38),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _load, child: const Text('Retry')),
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
                            Icon(Icons.block_outlined,
                                size: 48, color: _blockedBlue),
                            SizedBox(height: 12),
                            Text('No blocked accounts',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700)),
                            SizedBox(height: 6),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 36),
                              child: Text(
                                'Accounts you block will appear here. You can unblock them at any time.',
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
                            final busy = _unblocking.contains(id);
                            return Container(
                              decoration: BoxDecoration(
                                color: _blockedPanel,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFE1F5FE),
                                  child: Icon(Icons.person_outline,
                                      color: _blockedBlue),
                                ),
                                title: Text(
                                  _displayName(user),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  '${username.isNotEmpty ? '@$username · ' : ''}${_blockedDate(user['createdAt'])}',
                                  maxLines: 2,
                                ),
                                trailing: TextButton(
                                  onPressed:
                                      busy ? null : () => _unblock(user),
                                  child: busy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : const Text('Unblock'),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
      );
}
