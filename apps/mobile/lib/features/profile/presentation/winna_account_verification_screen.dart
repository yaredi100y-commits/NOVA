import 'package:flutter/material.dart';

import 'package:winna_mobile/features/auth/data/winna_auth_service.dart';
import '../data/winna_profile_service.dart';

const _verificationBlue = Color(0xFF20BFFF);

class WinnaAccountVerificationScreen extends StatefulWidget {
  const WinnaAccountVerificationScreen({
    super.key,
    required this.profileService,
  });

  final WinnaProfileService profileService;

  @override
  State<WinnaAccountVerificationScreen> createState() =>
      _WinnaAccountVerificationScreenState();
}

class _WinnaAccountVerificationScreenState
    extends State<WinnaAccountVerificationScreen> {
  Map<String, dynamic>? _details;
  bool _loading = true;
  bool _resendingEmail = false;
  String? _error;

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
      final details = await widget.profileService.fetchPersonalDetails();
      if (!mounted) return;
      setState(() {
        _details = details;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load verification status. Check your connection and try again.';
      });
    }
  }

  Future<void> _resendEmailCode() async {
    final email = _details?['email']?.toString().trim() ?? '';
    if (email.isEmpty || _resendingEmail) return;
    setState(() {
      _resendingEmail = true;
      _error = null;
    });
    try {
      await WinnaAuthService().resendVerification(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('If this email needs verification, a new code will be sent.'),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not request a new email code. Please try again later.';
        });
      }
    } finally {
      if (mounted) setState(() => _resendingEmail = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Account Verification')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : details == null
              ? _loadError()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      const Text(
                        'Keep your account details up to date.',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Verification helps WINNA protect your account and contact you when needed.',
                        style: TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 22),
                      _verificationCard(
                        icon: Icons.email_outlined,
                        title: 'Email address',
                        value: details['email']?.toString() ?? '',
                        verified: details['emailVerifiedAt'] != null,
                        action: details['emailVerifiedAt'] == null
                            ? TextButton(
                                onPressed: _resendingEmail || (details['email']?.toString().isEmpty ?? true)
                                    ? null
                                    : _resendEmailCode,
                                child: _resendingEmail
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Text('Resend code'),
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                      _verificationCard(
                        icon: Icons.phone_outlined,
                        title: 'Phone number',
                        value: details['phone']?.toString() ?? '',
                        verified: details['phoneVerifiedAt'] != null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                      ],
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F6FA),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.verified_user_outlined, color: _verificationBlue),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Verified Badge',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Text(
                                  'Coming later',
                                  style: TextStyle(color: Colors.black54, fontSize: 12),
                                ),
                              ],
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Public badge applications are not available yet. WINNA will announce the official review process when it is ready. Never share passwords or verification codes with anyone.',
                              style: TextStyle(color: Colors.black54, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _verificationCard({
    required IconData icon,
    required String title,
    required String value,
    required bool verified,
    Widget? action,
  }) {
    final hasValue = value.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE5E7EB)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: _verificationBlue, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(
                  hasValue ? value : 'Not provided',
                  style: const TextStyle(color: Colors.black54, fontSize: 13),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      verified ? Icons.check_circle : Icons.info_outline,
                      size: 15,
                      color: verified ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      verified ? 'Verified' : 'Not verified',
                      style: TextStyle(
                        color: verified ? Colors.green : Colors.orange.shade800,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget _loadError() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? 'Verification details are unavailable.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
}
