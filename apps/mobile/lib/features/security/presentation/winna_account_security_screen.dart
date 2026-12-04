import 'package:flutter/material.dart';

import '../data/winna_security_service.dart';
import '../../auth/data/winna_auth_service.dart';

const _securityBlue = Color(0xFF20BFFF);
const _securityPanel = Color(0xFFF3F6FA);

class WinnaAccountSecurityScreen extends StatefulWidget {
  const WinnaAccountSecurityScreen({super.key, required this.authService});
  final WinnaAuthService authService;

  @override
  State<WinnaAccountSecurityScreen> createState() => _WinnaAccountSecurityScreenState();
}

class _WinnaAccountSecurityScreenState extends State<WinnaAccountSecurityScreen> {
  late final WinnaSecurityService _service;
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = WinnaSecurityService(auth: widget.authService);
    _loadSessions();
  }

  @override
  void dispose() { _service.close(); super.dispose(); }

  Future<void> _loadSessions() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final sessions = await _service.fetchSessions();
      if (mounted) setState(() { _sessions = sessions; _loading = false; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _revokeSession(Map<String, dynamic> session) async {
    final id = session['id']?.toString() ?? '';
    if (id.isEmpty || _busy) return;
    final current = session['isCurrent'] == true;
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(current ? 'Sign out this device?' : 'Remove this device?'),
      content: Text(current ? 'You will be signed out of WINNA on this device.' : 'This device will no longer access your WINNA account.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Continue')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final revoked = await _service.revokeSession(id);
      if (current) {
        await widget.authService.clearSession();
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      if (!revoked) throw const WinnaSecurityException('That session is no longer active.');
      await _loadSessions();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeOthers() async {
    if (_busy) return;
    final count = _sessions.where((item) => item['isCurrent'] != true).length;
    if (count == 0) return;
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Sign out other devices?'),
      content: Text('This will sign out $count other active session(s). This device will remain signed in.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sign out others')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final revoked = await _service.revokeOtherSessions();
      await _loadSessions();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$revoked other session(s) signed out.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePassword() async {
    if (_busy) return;
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    var obscure = true;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        title: const Text('Change password'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: current, obscureText: obscure, decoration: const InputDecoration(labelText: 'Current password')),
          TextField(controller: next, obscureText: obscure, decoration: const InputDecoration(labelText: 'New password', helperText: 'Use at least 12 characters.')),
          TextField(controller: confirm, obscureText: obscure, decoration: const InputDecoration(labelText: 'Confirm new password')),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: () => refresh(() => obscure = !obscure),
            icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            label: Text(obscure ? 'Show passwords' : 'Hide passwords'),
          )),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Update password')),
        ],
      ),
    ));
    if (accepted != true || !mounted) { current.dispose(); next.dispose(); confirm.dispose(); return; }
    final currentValue = current.text;
    final newValue = next.text;
    final confirmValue = confirm.text;
    current.dispose(); next.dispose(); confirm.dispose();
    if (currentValue.isEmpty || newValue.length < 12 || newValue != confirmValue) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter your current password and a matching new password of at least 12 characters.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.changePassword(currentPassword: currentValue, newPassword: newValue);
      await widget.authService.clearSession();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed. Sign in again with your new password.')));
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _deviceName(Map<String, dynamic> session) {
    final agent = session['userAgent']?.toString().trim() ?? '';
    if (agent.isEmpty) return 'Device details unavailable';
    return agent.length > 100 ? '${agent.substring(0, 97)}…' : agent;
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Date unavailable';
    final local = date.toString();
    return local.length >= 16 ? local.substring(0, 16) : local;
  }

  @override
  Widget build(BuildContext context) {
    final otherCount = _sessions.where((item) => item['isCurrent'] != true).length;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Account Security')),
      body: RefreshIndicator(onRefresh: _loadSessions, child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: _securityPanel, borderRadius: BorderRadius.circular(14)),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.shield_outlined, color: _securityBlue, size: 28), SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Protect your WINNA account', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                SizedBox(height: 5), Text('Review signed-in devices and update your password when needed.', style: TextStyle(color: Colors.black54)),
              ])),
            ])),
          const SizedBox(height: 20),
          Row(children: [const Expanded(child: Text('ACTIVE SESSIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Colors.black54))), Text('${_sessions.length} active', style: const TextStyle(color: Colors.black54, fontSize: 12))]),
          const SizedBox(height: 8),
          if (_loading) const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
          else if (_error != null) Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: _securityPanel, borderRadius: BorderRadius.circular(12)), child: Column(children: [Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)), TextButton(onPressed: _loadSessions, child: const Text('Try again'))]))
          else if (_sessions.isEmpty) Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: _securityPanel, borderRadius: BorderRadius.circular(12)), child: const Text('No active sessions were returned by the server. Pull down to refresh.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)))
          else ..._sessions.map((session) {
            final isCurrent = session['isCurrent'] == true;
            return Container(margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: _securityPanel, borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: Colors.white, child: Icon(isCurrent ? Icons.phone_android : Icons.devices_outlined, color: _securityBlue)),
                title: Row(children: [Expanded(child: Text(isCurrent ? 'This device' : 'Signed-in device', style: const TextStyle(fontWeight: FontWeight.w600))), if (isCurrent) const Text('CURRENT', style: TextStyle(color: _securityBlue, fontSize: 10, fontWeight: FontWeight.bold))]),
                subtitle: Text('${_deviceName(session)}\nLast active: ${_dateLabel(session['lastUsedAt'] ?? session['createdAt'])}', maxLines: 3, overflow: TextOverflow.ellipsis),
                isThreeLine: true,
                trailing: IconButton(tooltip: isCurrent ? 'Sign out this device' : 'Remove device', onPressed: _busy ? null : () => _revokeSession(session), icon: const Icon(Icons.logout, color: Colors.redAccent)),
              ));
          }),
          if (!_loading && _error == null && otherCount > 0) OutlinedButton.icon(onPressed: _busy ? null : _revokeOthers, icon: const Icon(Icons.devices_other), label: Text('Sign out other devices ($otherCount)')),
          const SizedBox(height: 22),
          const Text('PASSWORD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Colors.black54)),
          const SizedBox(height: 8),
          Container(decoration: BoxDecoration(color: _securityPanel, borderRadius: BorderRadius.circular(12)), child: ListTile(
            leading: const Icon(Icons.password_outlined, color: _securityBlue),
            title: const Text('Change password', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Changing your password signs out all devices.'),
            trailing: const Icon(Icons.chevron_right), onTap: _busy ? null : _changePassword,
          )),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 18), child: Center(child: CircularProgressIndicator())),
        ],
      )),
    );
  }
}
