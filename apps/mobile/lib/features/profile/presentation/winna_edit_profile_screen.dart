import 'package:flutter/material.dart';
import '../data/winna_profile_service.dart';

const _profileBlue = Color(0xFF20BFFF);

class WinnaEditProfileScreen extends StatefulWidget {
  const WinnaEditProfileScreen({super.key, required this.profileService, required this.profile});
  final WinnaProfileService profileService;
  final Map<String, dynamic> profile;
  @override
  State<WinnaEditProfileScreen> createState() => _WinnaEditProfileScreenState();
}

class _WinnaEditProfileScreenState extends State<WinnaEditProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _bio;
  late String _accountType;
  late String _language;
  late bool _isPrivate;
  late bool _isAgeRestricted;
  bool _saving = false;
  String? _error;

  static const _types = ['PERSONAL', 'CREATOR', 'PUBLISHER', 'ADVERTISER', 'BUSINESS'];
  static const _languages = ['en', 'sw', 'fr', 'ar', 'es'];

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile['displayName']?.toString() ?? '');
    _username = TextEditingController(text: widget.profile['username']?.toString() ?? '');
    _bio = TextEditingController(text: widget.profile['bio']?.toString() ?? '');
    final type = widget.profile['accountType']?.toString() ?? 'PERSONAL';
    _accountType = _types.contains(type) ? type : 'PERSONAL';
    final language = widget.profile['preferredLanguage']?.toString() ?? 'en';
    _language = _languages.contains(language) ? language : 'en';
    _isPrivate = widget.profile['isPrivate'] == true;
    _isAgeRestricted = widget.profile['isAgeRestricted'] == true;
  }

  @override
  void dispose() { _name.dispose(); _username.dispose(); _bio.dispose(); super.dispose(); }

  Future<void> _save() async {
    if (_name.text.trim().length < 2 || _username.text.trim().replaceFirst(RegExp(r'^@'), '').length < 3) {
      setState(() => _error = 'Enter a name and a username with at least 3 characters.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final updated = await widget.profileService.updateMyProfile(
        displayName: _name.text, username: _username.text, bio: _bio.text,
        accountType: _accountType, preferredLanguage: _language, isPrivate: _isPrivate,
        isAgeRestricted: _isAgeRestricted,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit profile'), actions: [
      TextButton(onPressed: _saving ? null : _save, child: _saving
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const Text('Save', style: TextStyle(color: _profileBlue, fontWeight: FontWeight.bold))),
    ]),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      _field('Display name', _name, maxLength: 120),
      const SizedBox(height: 14),
      _field('Username', _username, prefix: '@', maxLength: 30),
      const SizedBox(height: 14),
      _field('Bio', _bio, maxLength: 500, maxLines: 4),
      const SizedBox(height: 18),
      const Text('Account type', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      DropdownButtonFormField<String>(
        value: _accountType, decoration: const InputDecoration(border: OutlineInputBorder()),
        items: _types.map((v) => DropdownMenuItem(value: v, child: Text(_pretty(v)))).toList(),
        onChanged: (v) { if (v != null) setState(() => _accountType = v); },
      ),
      const SizedBox(height: 16),
      const Text('Preferred language', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      DropdownButtonFormField<String>(
        value: _language, decoration: const InputDecoration(border: OutlineInputBorder()),
        items: _languages.map((v) => DropdownMenuItem(value: v, child: Text(_languageName(v)))).toList(),
        onChanged: (v) { if (v != null) setState(() => _language = v); },
      ),
      const SizedBox(height: 12),
      SwitchListTile(
        contentPadding: EdgeInsets.zero, activeColor: _profileBlue,
        title: const Text('Private profile'),
        subtitle: const Text('Only approved followers can view private profile content.'),
        value: _isPrivate, onChanged: (v) => setState(() => _isPrivate = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero, activeColor: _profileBlue,
        title: const Text('18+ audience restriction'),
        subtitle: const Text('When ON, only viewers whose WINNA account is marked 18+ can see your profile content. Guests and accounts without an adult age status are blocked.'),
        value: _isAgeRestricted,
        onChanged: (v) => setState(() => _isAgeRestricted = v),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: Colors.red)),
      ],
      const SizedBox(height: 20),
      FilledButton(onPressed: _saving ? null : _save, style: FilledButton.styleFrom(backgroundColor: _profileBlue, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50)),
        child: Text(_saving ? 'Saving...' : 'Save changes')),
    ]),
  );

  Widget _field(String label, TextEditingController controller, {String? prefix, int maxLength = 120, int maxLines = 1}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      TextField(controller: controller, maxLength: maxLength, maxLines: maxLines,
        decoration: InputDecoration(prefixText: prefix, border: const OutlineInputBorder(), counterText: '')),
    ],
  );

  static String _pretty(String value) => value[0] + value.substring(1).toLowerCase();
  static String _languageName(String value) => const {'en':'English','sw':'Kiswahili','fr':'Français','ar':'العربية','es':'Español'}[value] ?? value;
}