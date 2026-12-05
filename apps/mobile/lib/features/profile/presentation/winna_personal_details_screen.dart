import 'package:flutter/material.dart';

import 'package:winna_mobile/features/auth/data/winna_auth_service.dart';
import '../data/winna_profile_service.dart';

const _detailsBlue = Color(0xFF20BFFF);

class WinnaPersonalDetailsScreen extends StatefulWidget {
  const WinnaPersonalDetailsScreen({super.key, required this.profileService});

  final WinnaProfileService profileService;

  @override
  State<WinnaPersonalDetailsScreen> createState() => _WinnaPersonalDetailsScreenState();
}

class _WinnaPersonalDetailsScreenState extends State<WinnaPersonalDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _legalName = TextEditingController();
  final _countryRegion = TextEditingController();
  Map<String, dynamic>? _details;
  DateTime? _dateOfBirth;
  bool _loading = true;
  bool _saving = false;
  bool _resendingEmail = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _legalName.dispose();
    _countryRegion.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final value = await widget.profileService.fetchPersonalDetails();
      if (!mounted) return;
      _legalName.text = value['legalName']?.toString() ?? '';
      _countryRegion.text = value['countryRegion']?.toString() ?? '';
      final rawDate = value['dateOfBirth']?.toString();
      _dateOfBirth = rawDate == null || rawDate.isEmpty ? null : DateTime.tryParse(rawDate);
      setState(() { _details = value; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = error.toString(); });
    }
  }

  Future<void> _resendEmailVerification() async {
    final email = _details?['email']?.toString().trim() ?? '';
    if (email.isEmpty || _resendingEmail) return;
    setState(() { _resendingEmail = true; _error = null; });
    try {
      await WinnaAuthService().resendVerification(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('If this email still needs verification, a new code will be sent.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _resendingEmail = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Select your date of birth',
    );
    if (picked != null && mounted) setState(() => _dateOfBirth = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      final updated = await widget.profileService.updatePersonalDetails(
        legalName: _legalName.text.trim(),
        dateOfBirth: _dateOfBirth == null
            ? null
            : '${_dateOfBirth!.year.toString().padLeft(4, '0')}-${_dateOfBirth!.month.toString().padLeft(2, '0')}-${_dateOfBirth!.day.toString().padLeft(2, '0')}',
        countryRegion: _countryRegion.text.trim(),
      );
      if (!mounted) return;
      setState(() { _details = updated; _saving = false; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Personal details saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() { _saving = false; _error = error.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Personal Details')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && details == null
              ? _errorView()
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      const Text('Private account information',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      const Text('These details are private and are not displayed on your public profile.',
                        style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 22),
                      TextFormField(
                        controller: _legalName,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full / legal name',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => value == null || value.trim().isEmpty
                            ? 'Enter your full name'
                            : value.trim().length < 2 ? 'Enter a valid name' : null,
                      ),
                      const SizedBox(height: 14),
                      InkWell(
                        onTap: _saving ? null : _pickDate,
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Date of birth',
                            border: OutlineInputBorder(),
                            suffixIcon: Icon(Icons.calendar_month),
                          ),
                          child: Text(_dateOfBirth == null
                              ? 'Select date'
                              : '${_dateOfBirth!.day.toString().padLeft(2, '0')}/${_dateOfBirth!.month.toString().padLeft(2, '0')}/${_dateOfBirth!.year}'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _countryRegion,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Country / Region',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text('Account information',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 8),
                      _emailVerificationRow(details),
                      _readOnly('Phone number', details?['phone'], details?['phoneVerifiedAt'] != null ? 'Verified' : 'Not verified'),
                      _readOnly('Account type', details?['accountType']),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: _detailsBlue,
                          minimumSize: const Size.fromHeight(50),
                        ),
                        child: _saving
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('Save changes'),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _emailVerificationRow(Map<String, dynamic>? details) {
    final email = details?['email']?.toString() ?? '';
    final verified = details?['emailVerifiedAt'] != null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Email address', style: TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(email.isEmpty ? 'Not provided' : email),
      trailing: verified
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified, color: Colors.green, size: 18),
                SizedBox(width: 4),
                Text('Verified', style: TextStyle(color: Colors.green, fontSize: 12)),
              ],
            )
          : TextButton(
              onPressed: email.isEmpty || _resendingEmail ? null : _resendEmailVerification,
              child: _resendingEmail
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Resend code'),
            ),
    );
  }

  Widget _readOnly(String label, dynamic value, [String? status]) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text((value == null || value.toString().isEmpty) ? 'Not provided' : value.toString()),
    trailing: status == null ? null : Text(status,
      style: TextStyle(fontSize: 12, color: status == 'Verified' ? Colors.green : Colors.black54)),
  );

  Widget _errorView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error ?? 'Could not load personal details.', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _load, child: const Text('Retry')),
      ]),
    ),
  );
}
