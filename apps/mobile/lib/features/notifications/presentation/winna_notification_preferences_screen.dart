import 'package:flutter/material.dart';
import '../data/winna_notifications_service.dart';

const _notificationBlue = Color(0xFF20BFFF);
const _notificationPanel = Color(0xFFF3F6FA);

class WinnaNotificationPreferencesScreen extends StatefulWidget {
  const WinnaNotificationPreferencesScreen({
    super.key,
    required this.service,
  });

  final WinnaNotificationsService service;

  @override
  State<WinnaNotificationPreferencesScreen> createState() =>
      _WinnaNotificationPreferencesScreenState();
}

class _WinnaNotificationPreferencesScreenState
    extends State<WinnaNotificationPreferencesScreen> {
  Map<String, bool> _values = {
    'pushSocial': true,
    'pushMessages': true,
    'pushSystem': true,
  };
  Map<String, bool> _savedValues = {
    'pushSocial': true,
    'pushMessages': true,
    'pushSystem': true,
  };
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _hasChanges => _values.entries.any(
    (entry) => _savedValues[entry.key] != entry.value,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final values = await widget.service.fetchPreferences();
      if (!mounted) return;
      setState(() {
        _values = Map<String, bool>.from(values);
        _savedValues = Map<String, bool>.from(values);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  void _change(String key, bool value) {
    setState(() => _values = {..._values, key: value});
  }

  Future<void> _save() async {
    if (!_hasChanges || _saving) return;
    setState(() => _saving = true);
    try {
      final updated = await widget.service.updatePreferences(_values);
      if (!mounted) return;
      setState(() {
        _values = Map<String, bool>.from(updated);
        _savedValues = Map<String, bool>.from(updated);
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification preferences saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(
          error.toString().replaceFirst('Bad state: ', ''),
        )),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(
      title: const Text('Notifications'),
      actions: [
        TextButton(
          onPressed: _loading || _saving || !_hasChanges ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? _errorState()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _notificationPanel,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.notifications_active_outlined,
                            color: _notificationBlue, size: 24),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Choose which push alerts WINNA can send to this device. '
                            'Your notifications and messages will still remain available in Inbox.',
                            style: TextStyle(height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text('PUSH NOTIFICATIONS',
                    style: TextStyle(
                      color: Colors.black54, fontSize: 11,
                      fontWeight: FontWeight.w700, letterSpacing: 1.1,
                    )),
                  const SizedBox(height: 8),
                  _group([
                    _preference(
                      icon: Icons.favorite_border,
                      title: 'Likes, comments & follows',
                      subtitle: 'Activity and social interactions on your content.',
                      keyName: 'pushSocial',
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    _preference(
                      icon: Icons.chat_bubble_outline,
                      title: 'Messages',
                      subtitle: 'New direct and group message alerts.',
                      keyName: 'pushMessages',
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    _preference(
                      icon: Icons.campaign_outlined,
                      title: 'System updates',
                      subtitle: 'Important service announcements and updates.',
                      keyName: 'pushSystem',
                    ),
                  ]),
                  const SizedBox(height: 16),
                  const Text(
                    'Important account-security alerts may still be delivered '
                    'when required to protect your account.',
                    style: TextStyle(color: Colors.black54, fontSize: 12, height: 1.4),
                  ),
                  if (_hasChanges) ...[
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: _notificationBlue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(_saving ? 'Saving…' : 'Save changes'),
                    ),
                  ],
                ],
              ),
  );

  Widget _preference({
    required IconData icon,
    required String title,
    required String subtitle,
    required String keyName,
  }) => SwitchListTile.adaptive(
    value: _values[keyName] ?? true,
    onChanged: _saving ? null : (value) => _change(keyName, value),
    activeColor: _notificationBlue,
    secondary: Icon(icon, color: _notificationBlue),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
  );

  Widget _group(List<Widget> children) => Container(
    decoration: BoxDecoration(
      color: _notificationPanel,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(children: children),
  );

  Widget _errorState() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 42, color: Colors.black45),
          const SizedBox(height: 12),
          const Text('Could not load notification preferences.',
            textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}
