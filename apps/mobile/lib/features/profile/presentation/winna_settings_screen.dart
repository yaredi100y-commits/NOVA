import 'package:flutter/material.dart';
import 'winna_about_screen.dart';
import 'winna_help_support_screen.dart';

const _settingsBlue = Color(0xFF20BFFF);
const _settingsPanel = Color(0xFFF3F6FA);

class WinnaSettingsScreen extends StatelessWidget {
  const WinnaSettingsScreen({
    super.key,
    required this.profile,
    required this.locale,
    required this.onLocaleChanged,
    required this.onPersonalDetails,
    required this.onAccountVerification,
    required this.onNotifications,
    required this.onContentPlayback,
    required this.onPrivacy,
    required this.onLogout,
    required this.onAccountSecurity,
    required this.onAccountPermissions,
    required this.onWalletCoins,
    required this.onPromote,
    required this.onBlockedAccounts,
    required this.onMutedAccounts,
  });

  final Map<String, dynamic> profile;
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback onPersonalDetails;
  final VoidCallback onAccountVerification;
  final VoidCallback onNotifications;
  final VoidCallback onContentPlayback;
  final VoidCallback onPrivacy;
  final VoidCallback onLogout;
  final Future<bool?> Function() onAccountSecurity;
  final VoidCallback onAccountPermissions;
  final VoidCallback onWalletCoins;
  final VoidCallback onPromote;
  final VoidCallback onBlockedAccounts;
  final VoidCallback onMutedAccounts;

  static const _languageNames = <String, String>{
    'en': 'English', 'sw': 'Kiswahili', 'fr': 'Français',
    'ar': 'العربية', 'es': 'Español',
  };

  @override
  Widget build(BuildContext context) {
    final accountType = profile['accountType']?.toString() ?? 'PERSONAL';
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _section('ACCOUNT', [
            _item(context, Icons.verified_user_outlined, 'Account verification',
              'Check email and phone verification status', onAccountVerification),
            _item(context, Icons.person_outline, 'Personal details',
              'Legal name, date of birth, contact and account details', onPersonalDetails),
            _item(context, Icons.lock_outline, 'Privacy',
              'Private profile and audience controls', onPrivacy),
            _item(context, Icons.block_outlined, 'Blocked accounts',
              'Review and unblock accounts you have blocked', onBlockedAccounts),
            _item(context, Icons.volume_off_outlined, 'Muted accounts',
              'Review accounts whose posts and notifications are hidden', onMutedAccounts),
            _item(context, Icons.admin_panel_settings_outlined, 'Account permissions',
              'Features available to your account type', onAccountPermissions),
          ]),
          _section('PREFERENCES', [
            _item(context, Icons.notifications_none, 'Notifications',
              'Likes, follows, messages and system alerts', onNotifications),
            _item(context, Icons.language, 'Language',
              _languageNames[locale.languageCode] ?? 'English',
              () => _chooseLanguage(context)),
            _item(context, Icons.play_circle_outline, 'Content & playback',
              'Video autoplay and sound preferences', onContentPlayback),
          ]),
          _section('ACCOUNT TOOLS', [
            _accountTools(accountType),
            _item(context, Icons.campaign_outlined, 'Promote',
              'Create and manage promotions for your content.', onPromote),
          ]),
          _section('WALLET & SECURITY', [
            _item(context, Icons.account_balance_wallet_outlined, 'Wallet & Coins',
              'View your Coins balance and transaction history.', onWalletCoins),
            _item(context, Icons.shield_outlined, 'Account Security',
              'Manage signed-in devices and password.', () => _openAccountSecurity(context)),
            _item(context, Icons.help_outline, 'Help & Support',
              'Browse help articles and share feedback', () {
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const WinnaHelpSupportScreen(),
                ));
              }),
          ]),
          _section('ABOUT', [
            _item(context, Icons.info_outline, 'About WINNA',
              'App information and platform details', () {
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const WinnaAboutScreen(),
                ));
              }),
          ]),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: onLogout,
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            label: const Text('Sign out', style: TextStyle(color: Colors.redAccent)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              side: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountTools(String type) {
    final Map<String, List<String>> tools = {
      'PERSONAL': ['Personal profile', 'Friends', 'Saved content'],
      'ARTIST': ['Artist dashboard', 'Music portfolio', 'Music releases', 'Fan insights', 'Gift reports'],
      'CREATOR': ['Creator dashboard', 'Content analytics', 'Audience insights', 'Collaborations', 'Gift reports'],
      'BUSINESS': ['Business profile', 'Products & services', 'Business analytics', 'Customer contacts'],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(_pretty(type),
            style: const TextStyle(fontWeight: FontWeight.w700, color: _settingsBlue)),
        ),
        ...?(tools[type] ?? tools['PERSONAL'])?.map((name) => ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: const Icon(Icons.tune, color: _settingsBlue, size: 20),
          title: Text(name),
          subtitle: const Text('Account-specific tools'),
        )),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(title, style: const TextStyle(
          color: Colors.black54, fontSize: 11, fontWeight: FontWeight.w700,
          letterSpacing: 1.1)),
      ),
      Container(
        decoration: BoxDecoration(
          color: _settingsPanel,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(children: children),
      ),
    ]),
  );

  Widget _item(BuildContext context, IconData icon, String title,
      String subtitle, VoidCallback onTap) => ListTile(
    leading: Icon(icon, color: _settingsBlue),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );


  Future<void> _openAccountSecurity(BuildContext context) async {
    final signedOut = await onAccountSecurity();
    if (signedOut == true && context.mounted) Navigator.of(context).pop(true);
  }

  Future<void> _chooseLanguage(BuildContext context) async {
    const languages = ['en', 'sw', 'fr', 'ar', 'es'];
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: languages.map((code) => ListTile(
            title: Text(_languageNames[code] ?? code),
            trailing: locale.languageCode == code
                ? const Icon(Icons.check, color: _settingsBlue) : null,
            onTap: () => Navigator.pop(sheetContext, code),
          )).toList(),
        ),
      ),
    );
    if (selected != null) onLocaleChanged(Locale(selected));
  }

  static String _pretty(String value) => value.isEmpty
      ? 'Personal'
      : value[0] + value.substring(1).toLowerCase();
}
