import 'package:flutter/material.dart';

const _aboutBlue = Color(0xFF20BFFF);
const _aboutPanel = Color(0xFFF3F6FA);

class WinnaAboutScreen extends StatelessWidget {
  const WinnaAboutScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: const Text('About WINNA')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
      children: [
        Center(
          child: Column(children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F7FF),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(Icons.play_circle_filled,
                color: _aboutBlue, size: 58),
            ),
            const SizedBox(height: 16),
            const Text('WINNA', style: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
            const SizedBox(height: 6),
            const Text('Content, creators and community',
              style: TextStyle(color: Colors.black54)),
          ]),
        ),
        const SizedBox(height: 30),
        _section('ABOUT THE APP', const Text(
          'WINNA is a place to discover content, share your creativity, '
          'connect with people and follow the creators and businesses you care about.',
          style: TextStyle(height: 1.5),
        )),
        const SizedBox(height: 14),
        _section('APP INFORMATION', const Column(children: [
          _InfoRow(label: 'App name', value: 'WINNA'),
          Divider(height: 18),
          _InfoRow(label: 'Version', value: '0.1.0'),
          Divider(height: 18),
          _InfoRow(label: 'Build', value: '1'),
        ])),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _aboutPanel,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_outlined, color: _aboutBlue),
              SizedBox(width: 10),
              Expanded(child: Text(
                'Keep WINNA updated to receive improvements and security fixes. '
                'Use the in-app Settings and Inbox to manage your account and messages.',
                style: TextStyle(height: 1.45),
              )),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Center(child: Text('© WINNA',
          style: TextStyle(color: Colors.black45, fontSize: 12))),
      ],
    ),
  );

  static Widget _section(String title, Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _aboutPanel,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(
          color: _aboutBlue, fontSize: 11, fontWeight: FontWeight.w700,
          letterSpacing: 1.1)),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label,
        style: const TextStyle(color: Colors.black54))),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );
}
