import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/winna_auth_service.dart';
import '../../profile/data/winna_profile_service.dart';

const _authBlue = Color(0xFF20BFFF);
const _authPanel = Color(0xFFF3F6FA);

class WinnaAuthScreen extends StatefulWidget {
  const WinnaAuthScreen({super.key});

  @override
  State<WinnaAuthScreen> createState() => _WinnaAuthScreenState();
}

enum _AuthMode { login, signupOptions, register, verify, completeProfile, enterWinna, forgot, reset }

class _WinnaAuthScreenState extends State<WinnaAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _code = TextEditingController();
  final _bio = TextEditingController();
  final _auth = WinnaAuthService();
  late final WinnaProfileService _profileService = WinnaProfileService(auth: _auth);
  _AuthMode _mode = _AuthMode.login;
  bool _busy = false;
  bool _hidePassword = true;
  int _registrationStep = 0;
  bool _termsAccepted = false;
  bool _privacyAccepted = false;
  DateTime? _dateOfBirth;
  bool _photoAdded = false;
  String _photoStatus = 'Profile photo is optional.';
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _code.dispose();
    _bio.dispose();
    _profileService.close();
    _auth.close();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {bool authenticated = false}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      await action();
      if (!mounted) return;
      if (authenticated) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? value, String label, {int min = 1}) {
    if (value == null || value.trim().isEmpty) return 'Enter $label.';
    if (value.trim().length < min) return '$label must contain at least $min characters.';
    return null;
  }

  String? _emailValidator(String? value) {
    if (value == null || value.trim().isEmpty) return 'Enter your email address.';
    if (value.trim().length > 320) return 'Email address is too long.';
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
        ? null : 'Enter a valid email address.';
  }

  bool get _passwordLengthOk => _password.text.length >= 12 && _password.text.length <= 72;

  String? _loginPasswordValidator(String? value) {
    final password = value ?? '';
    if (password.length < 6 || password.length > 72) return 'Enter a valid password.';
    return null;
  }

  String? _passwordValidator(String? value) {
    final password = value ?? '';
    if (password.length < 12 || password.length > 72) return 'Password must contain 12–72 characters.';
    return null;
  }

  Widget _passwordRule(bool passed, String label) => Padding(
    padding: const EdgeInsets.only(top: 5),
    child: Row(children: [
      Icon(passed ? Icons.check_circle : Icons.cancel, size: 16, color: passed ? Colors.green : Colors.red),
      const SizedBox(width: 7),
      Text(label, style: TextStyle(fontSize: 12, color: passed ? Colors.green.shade700 : Colors.red.shade700)),
    ]),
  );

  Widget _passwordRules() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _passwordRule(_passwordLengthOk, '12–72 characters; long passphrases are allowed'),
    ],
  );

  String get _dateOfBirthIso => _dateOfBirth == null ? '' : '${_dateOfBirth!.year.toString().padLeft(4, '0')}-${_dateOfBirth!.month.toString().padLeft(2, '0')}-${_dateOfBirth!.day.toString().padLeft(2, '0')}';

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final initial = DateTime(now.year - 18, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, now.month, now.day),
      helpText: 'Select your date of birth',
    );
    if (picked != null && mounted) setState(() { _dateOfBirth = picked; _error = null; });
  }

  Future<void> _register() => _run(() async {
    if (_dateOfBirth == null) {
      setState(() => _error = 'Select your date of birth to continue.');
      return;
    }
    if (!_termsAccepted || !_privacyAccepted) {
      setState(() => _error = 'Please accept the Terms of Service and Privacy Policy to continue.');
      return;
    }
    await _auth.register(email: _email.text, password: _password.text,
      displayName: _name.text, username: _username.text,
      dateOfBirth: _dateOfBirthIso,
      termsAccepted: _termsAccepted, privacyAccepted: _privacyAccepted);
    if (!mounted) return;
    setState(() {
      _mode = _AuthMode.verify;
      _notice = 'A six-digit verification code has been sent to your email.';
    });
  });

  Future<void> _verify() => _run(() async {
    await _auth.verifyEmail(email: _email.text, code: _code.text);
    if (!mounted) return;
    setState(() {
      _mode = _AuthMode.completeProfile;
      _notice = 'Your email is verified. Your account is now active.';
      _password.clear();
      _code.clear();
    });
  });

  Future<void> _pickProfilePhoto() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    final path = picked?.files.single.path;
    if (path == null || path.isEmpty || !mounted) return;
    setState(() { _busy = true; _error = null; _photoStatus = 'Uploading and checking photo…'; });
    try {
      await _profileService.uploadProfileImage(
        File(path),
        purpose: 'AVATAR',
        onProgress: (progress, stage) {
          if (!mounted) return;
          final percent = (progress == null) ? '' : ' ' + (progress * 100).round().toString() + '%';
          setState(() => _photoStatus = stage + percent);
        },
      );
      if (mounted) setState(() { _photoAdded = true; _photoStatus = 'Profile photo added.'; });
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _photoStatus = 'Photo was not added. You can skip it.'; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finishProfile({required bool saveBio}) async {
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      if (saveBio) {
        await _profileService.updateMyProfile(
          displayName: _name.text,
          username: _username.text,
          bio: _bio.text,
          accountType: 'PERSONAL',
          preferredLanguage: 'en',
          isPrivate: false,
          isAgeRestricted: false,
        );
      }
      if (!mounted) return;
      setState(() {
        _mode = _AuthMode.enterWinna;
        _notice = saveBio ? 'Your profile details have been saved.' : 'You can complete your profile later from Profile.';
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() => _run(
    () => _auth.login(email: _email.text, password: _password.text),
    authenticated: true,
  );

  Future<void> _resendCode() async {
    if (_emailValidator(_email.text) != null) {
      setState(() => _error = 'Enter a valid email address first.');
      return;
    }
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      await _auth.resendVerification(email: _email.text);
      if (mounted) setState(() => _notice = 'If verification is still required, a new code will be sent.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestReset() => _run(() async {
    await _auth.requestPasswordReset(email: _email.text);
    if (!mounted) return;
    setState(() {
      _mode = _AuthMode.reset;
      _notice = 'If the account exists, a password reset code will be sent to your email.';
    });
  });

  Future<void> _resetPassword() => _run(() async {
    await _auth.resetPassword(email: _email.text, code: _code.text, newPassword: _password.text);
    if (!mounted) return;
    setState(() {
      _mode = _AuthMode.login;
      _password.clear();
      _code.clear();
      _notice = 'Password updated. Sign in using your new password.';
    });
  });

  Widget _field(TextEditingController controller, String label, {
    TextInputType? keyboard, String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    validator: validator,
    decoration: InputDecoration(
      labelText: label, filled: true, fillColor: _authPanel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isRegister = _mode == _AuthMode.register;
    final isSignupOptions = _mode == _AuthMode.signupOptions;
    final isVerify = _mode == _AuthMode.verify;
    final isCompleteProfile = _mode == _AuthMode.completeProfile;
    final isEnterWinna = _mode == _AuthMode.enterWinna;
    final isForgot = _mode == _AuthMode.forgot;
    final isReset = _mode == _AuthMode.reset;
    final isLogin = _mode == _AuthMode.login;
    final registrationDetailsStep = isRegister && _registrationStep == 0;
    final registrationSecurityStep = isRegister && _registrationStep == 1;
    final title = isSignupOptions ? 'Create your WINNA account'
        : isEnterWinna ? 'You are ready for WINNA'
        : isCompleteProfile ? 'Complete your profile'
        : isVerify ? 'Verify your email'
        : isRegister ? 'Create your WINNA account'
        : isForgot ? 'Reset your password'
        : isReset ? 'Choose a new password' : 'Welcome back';
    return Scaffold(
      appBar: AppBar(title: const Text('WINNA Account'), leading: IconButton(
        tooltip: 'Back', onPressed: () => Navigator.of(context).pop(false),
        icon: const Icon(Icons.arrow_back),
      )),
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(key: _formKey, child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.account_circle_outlined, size: 62, color: _authBlue),
              const SizedBox(height: 14),
              Text(title, textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                isSignupOptions ? 'Email is the main signup method. You can also choose another sign-in method when it is available.'
                : isEnterWinna ? 'Your PERSONAL account is ready. You can now enter WINNA.'
                : isCompleteProfile ? 'Add a short bio if you like. You can skip this and add a profile photo or more details later.'
                : isVerify ? 'Enter the six-digit code sent to your email address.'
                : isReset ? 'Enter the code sent to your email and your new password.'
                : isForgot ? 'We will send a password reset code if the account is registered.'
                : isRegister ? (registrationDetailsStep ? 'Enter your name, username and email to get started.' : 'Secure your account and review the required agreements.')
                : 'Sign in to access your account and Inbox.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              if (isRegister || isVerify || isCompleteProfile || isEnterWinna) ...[
                Text(isRegister ? 'Step ${_registrationStep + 1} of 5' : isVerify ? 'Step 3 of 5' : isCompleteProfile ? 'Step 4 of 5' : 'Step 5 of 5', textAlign: TextAlign.center,
                  style: const TextStyle(color: _authBlue, fontWeight: FontWeight.w600)),
                const SizedBox(height: 14),
              ],
              if (isSignupOptions) ...[
                FilledButton.icon(
                  onPressed: _busy ? null : () => setState(() {
                    _mode = _AuthMode.register;
                    _registrationStep = 0;
                    _error = null;
                    _notice = null;
                  }),
                  icon: const Icon(Icons.mail_outline),
                  label: const Text('Continue with Email'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _authBlue,
                    foregroundColor: const Color(0xFF07111F),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('OR CONTINUE WITH', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => setState(() => _notice =
                    'Phone signup is not active yet. It will be enabled after SMS OTP verification is configured.'),
                  icon: const Icon(Icons.phone_iphone),
                  label: const Text('Phone Number'),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => setState(() => _notice =
                      'Apple signup is not active yet. Secure Apple Sign-In setup is still required.'),
                    icon: const Text('', style: TextStyle(fontSize: 21)),
                    label: const Text('Apple'),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => setState(() => _notice =
                      'Google signup is not active yet. Secure Google OAuth setup is still required.'),
                    icon: const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF4285F4))),
                    label: const Text('Google'),
                  )),
                ]),
                const SizedBox(height: 8),
                const Text('Email is available now. Phone, Apple and Google will be enabled after their verification providers are connected.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12)),
              ],
              if (registrationDetailsStep) ...[
                _field(_name, 'Display name', validator: (v) {
                  final error = _required(v, 'your display name', min: 2);
                  if (error != null) return error;
                  return v!.trim().length <= 80 ? null : 'Display name must be 80 characters or fewer.';
                }),
                const SizedBox(height: 12),
                _field(_username, 'Username', validator: (v) {
                  final error = _required(v, 'a username', min: 3);
                  if (error != null) return error;
                  if (v!.trim().length > 30) return 'Username must be 30 characters or fewer.';
                  return RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(v.trim())
                      ? null : 'Use letters, numbers and underscores only.';
                }),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickDateOfBirth,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(_dateOfBirth == null ? 'Date of birth (required)' : 'Date of birth: $_dateOfBirthIso'),
                ),
                const SizedBox(height: 6),
                const Text('WINNA is for people aged 14 and older. Your full birth date is used for the age check and is not stored; only your age group is saved.',
                  style: TextStyle(color: Colors.black54, fontSize: 12)),
                const SizedBox(height: 12),
              ],
              if (registrationDetailsStep || isLogin || isForgot || isVerify) _field(_email, 'Email address',
                keyboard: TextInputType.emailAddress, validator: _emailValidator),
              if (isCompleteProfile) ...[
                _field(_bio, 'Bio (optional)'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickProfilePhoto,
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(_photoAdded ? 'Change profile photo' : 'Add profile photo (optional)'),
                ),
                Text(_photoStatus, style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ],
              if (isVerify || isReset) ...[
                const SizedBox(height: 12),
                _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                  validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                    ? null : 'Enter the six-digit code.'),
              ],
              if (registrationSecurityStep || (!isRegister && !isVerify && !isCompleteProfile && !isEnterWinna && !isForgot)) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password, obscureText: _hidePassword,
                  onChanged: (_) => setState(() {}),
                  validator: isLogin ? _loginPasswordValidator : _passwordValidator,
                  decoration: InputDecoration(
                    labelText: isLogin ? 'Password' : 'Password (12–72 characters)', filled: true, fillColor: _authPanel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
                if (registrationSecurityStep || isReset) ...[
                  const SizedBox(height: 8),
                  _passwordRules(),
                ],
                if (registrationSecurityStep) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmPassword,
                    obscureText: _hidePassword,
                    onChanged: (_) => setState(() {}),
                    validator: (value) => value == _password.text ? null : 'Passwords do not match.',
                    decoration: InputDecoration(
                      labelText: 'Confirm password', filled: true, fillColor: _authPanel,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      suffixIcon: Icon(_confirmPassword.text.isEmpty ? Icons.circle_outlined : _confirmPassword.text == _password.text ? Icons.check_circle : Icons.cancel,
                        color: _confirmPassword.text.isEmpty ? Colors.grey : _confirmPassword.text == _password.text ? Colors.green : Colors.red),
                    ),
                  ),
                  const SizedBox(height: 14),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _termsAccepted,
                    onChanged: _busy ? null : (value) => setState(() { _termsAccepted = value ?? false; _error = null; }),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('I agree to the Terms of Service'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _privacyAccepted,
                    onChanged: _busy ? null : (value) => setState(() { _privacyAccepted = value ?? false; _error = null; }),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('I acknowledge the Privacy Policy'),
                  ),
                  const Text('Your account will start as PERSONAL. You can complete your profile later.',
                    style: TextStyle(color: Colors.black54, fontSize: 13)),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: const TextStyle(color: Colors.redAccent)),
              ],
              if (_notice != null) ...[
                const SizedBox(height: 14),
                Text(_notice!, style: const TextStyle(color: _authBlue)),
              ],
              const SizedBox(height: 20),
              if (!isSignupOptions) FilledButton(
                onPressed: _busy ? null : (isVerify ? _verify
                  : isCompleteProfile ? () => _finishProfile(saveBio: true)
                  : isEnterWinna ? () => Navigator.of(context).pop(true)
                  : registrationDetailsStep ? () {
                    if (_formKey.currentState!.validate()) {
                      if (_dateOfBirth == null) {
                        setState(() => _error = 'Select your date of birth to continue.');
                      } else {
                        setState(() { _registrationStep = 1; _error = null; _notice = null; });
                      }
                    }
                  } : isRegister ? _register : isForgot ? _requestReset : isReset ? _resetPassword : _login),
                style: FilledButton.styleFrom(backgroundColor: _authBlue,
                  foregroundColor: const Color(0xFF07111F),
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(isEnterWinna ? 'Enter WINNA' : isCompleteProfile ? 'Save and continue' : isVerify ? 'Verify email' : registrationDetailsStep ? 'Continue' : isRegister ? 'Create account'
                    : isForgot ? 'Send reset code' : isReset ? 'Update password' : 'Log in'),
              ),
              const SizedBox(height: 12),
              if (isLogin)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.forgot; _error = null; _notice = null;
                }), child: const Text('Forgot password?')),
              if (registrationSecurityStep)
                TextButton(onPressed: _busy ? null : () => setState(() { _registrationStep = 0; _error = null; _notice = null; }),
                  child: const Text('Back to details')),
              if (!isVerify && !isCompleteProfile && !isEnterWinna && !isForgot && !isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = isLogin ? _AuthMode.signupOptions : _AuthMode.login;
                  _registrationStep = 0; _error = null; _notice = null;
                }), child: Text(isLogin ? 'New to WINNA? Create an account' : 'Back to log in')),
              if (isVerify)
                TextButton(onPressed: _busy ? null : _resendCode,
                  child: const Text('Resend verification code')),
              if (isForgot || isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.login; _error = null; _notice = null; _code.clear(); _password.clear();
                }), child: const Text('Back to log in')),
              if (isLogin) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: null,
                        icon: const Text('', style: TextStyle(fontSize: 22)),
                        label: const Text('Apple'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: null,
                        icon: const Text('G', style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold,
                          color: Color(0xFF4285F4),
                        )),
                        label: const Text('Google'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Apple and Google sign-in will be enabled after secure provider setup.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ],
            ],
          )),
        ),
      ))),
    );
  }
}
