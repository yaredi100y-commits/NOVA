import 'package:flutter/material.dart';
import '../data/winna_profile_service.dart';
const _permissionsBlue = Color(0xFF20BFFF);
class WinnaAccountPermissionsScreen extends StatefulWidget {
  const WinnaAccountPermissionsScreen({super.key, required this.profileService});
  final WinnaProfileService profileService;
  @override
  State<WinnaAccountPermissionsScreen> createState() => _WinnaAccountPermissionsScreenState();
}
class _WinnaAccountPermissionsScreenState extends State<WinnaAccountPermissionsScreen> {
  late Future<Map<String, dynamic>> _permissions;
  static const _labels = <String, String>{
    'HOME':'Home feed','WATCH':'Watch','INBOX':'Inbox','POSTS':'Posts','STORIES':'Stories',
    'PROMOTE':'Promote','WALLET_COINS':'Wallet & Coins','ACCOUNT_SECURITY':'Account Security',
    'SUPPORT':'Help & Support','PERSONAL_PROFILE':'Personal profile','FRIENDS':'Friends',
    'SAVED_CONTENT':'Saved content','ARTIST_DASHBOARD':'Artist dashboard',
    'MUSIC_PORTFOLIO':'Music portfolio','MUSIC_RELEASES':'Music releases',
    'FAN_INSIGHTS':'Fan insights','GIFT_REPORTS':'Gift reports',
    'CREATOR_DASHBOARD':'Creator dashboard','CONTENT_ANALYTICS':'Content analytics',
    'AUDIENCE_INSIGHTS':'Audience insights','COLLABORATIONS':'Collaborations',
    'BUSINESS_PROFILE':'Business profile','PRODUCTS_SERVICES':'Products & services',
    'BUSINESS_ANALYTICS':'Business analytics','CUSTOMER_CONTACTS':'Customer contacts',
  };
  @override
  void initState() { super.initState(); _reload(); }
  void _reload() => _permissions = widget.profileService.fetchMyPermissions();
  String _pretty(String value) => value.isEmpty ? 'Personal' : value[0] + value.substring(1).toLowerCase();
  Widget _features(List<dynamic> values) => Column(children: values.map((value) {
    final key = value.toString();
    return ListTile(dense: true,
      leading: const Icon(Icons.check_circle_outline, color: _permissionsBlue, size: 21),
      title: Text(_labels[key] ?? key.replaceAll('_', ' ')));
  }).toList());
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: const Text('Account permissions')),
    body: FutureBuilder<Map<String, dynamic>>(future: _permissions, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_outlined, size: 42, color: Colors.black45),
          const SizedBox(height: 12),
          const Text('Could not load account permissions.', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => setState(_reload), child: const Text('Try again')),
        ])));
      final data = snapshot.data ?? <String, dynamic>{};
      final common = data['commonFeatures'] is List ? data['commonFeatures'] as List : <dynamic>[];
      final exclusive = data['exclusiveFeatures'] is List ? data['exclusiveFeatures'] as List : <dynamic>[];
      return ListView(padding: const EdgeInsets.all(16), children: [
        Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFF3F6FA), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('CURRENT ACCOUNT TYPE', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: 6),
            Text(_pretty(data['accountType']?.toString() ?? 'PERSONAL'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _permissionsBlue)),
            const SizedBox(height: 4),
            const Text('Your account type determines which specialised tools are available.'),
          ])),
        const SizedBox(height: 20),
        const Text('AVAILABLE TO ALL ACCOUNTS', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w700, letterSpacing: 1)),
        const SizedBox(height: 8),
        Card(color: const Color(0xFFF3F6FA), child: _features(common)),
        const SizedBox(height: 18),
        const Text('EXCLUSIVE ACCOUNT FEATURES', style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w700, letterSpacing: 1)),
        const SizedBox(height: 8),
        Card(color: const Color(0xFFF3F6FA), child: _features(exclusive)),
        const SizedBox(height: 12),
        const Text('This page shows the permissions currently returned by WINNA.', style: TextStyle(color: Colors.black54, fontSize: 12)),
      ]);
    }),
  );
}
