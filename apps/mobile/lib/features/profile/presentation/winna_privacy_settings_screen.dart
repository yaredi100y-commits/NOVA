import 'package:flutter/material.dart';

import '../data/winna_profile_service.dart';

const _privacyBlue = Color(0xFF20BFFF);

class WinnaPrivacySettingsScreen extends StatefulWidget {
  const WinnaPrivacySettingsScreen({
    super.key,
    required this.profileService,
    required this.profile,
  });

  final WinnaProfileService profileService;
  final Map<String, dynamic> profile;

  @override
  State<WinnaPrivacySettingsScreen> createState() => _WinnaPrivacySettingsScreenState();
}

class _WinnaPrivacySettingsScreenState extends State<WinnaPrivacySettingsScreen> {
  late bool _isPrivate;
  late bool _isAgeRestricted;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _isPrivate = widget.profile['isPrivate'] == true;
    _isAgeRestricted = widget.profile['isAgeRestricted'] == true;
  }

  Future<void> _save({bool? privateProfile, bool? ageRestricted}) async {
    final nextPrivate = privateProfile ?? _isPrivate;
    final nextAgeRestricted = ageRestricted ?? _isAgeRestricted;
    setState(() { _saving = true; _error = null; });
    try {
      final updated = await widget.profileService.updatePrivacySettings(
        isPrivate: nextPrivate,
        isAgeRestricted: nextAgeRestricted,
      );
      if (!mounted) return;
      setState(() {
        _isPrivate = updated['isPrivate'] == true;
        _isAgeRestricted = updated['isAgeRestricted'] == true;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Privacy settings updated.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() { _saving = false; _error = error.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Privacy')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Control your audience',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Choose who can follow you and who can view your public content.',
            style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 18),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            secondary: const Icon(Icons.lock_outline, color: _privacyBlue),
            title: const Text('Private profile', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('People must send a follow request. Only approved followers can view your profile content and follower lists.'),
            value: _isPrivate,
            onChanged: _saving ? null : (value) => _save(privateProfile: value),
          ),
          const Divider(height: 1),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            secondary: const Icon(Icons.shield_outlined, color: _privacyBlue),
            title: const Text('18+ audience restriction', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Restrict this account’s public content to viewers whose account age eligibility is confirmed as 18 or older.'),
            value: _isAgeRestricted,
            onChanged: _saving ? null : (value) => _save(ageRestricted: value),
          ),
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _saving ? null : () => _save(),
                child: const Text('Retry'),
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Text('Privacy rules are enforced by WINNA’s API. Changing these switches updates your account settings; it does not change the age eligibility recorded for your account.',
            style: TextStyle(color: Colors.black54, fontSize: 12)),
        ],
      ),
    );
  }
}
