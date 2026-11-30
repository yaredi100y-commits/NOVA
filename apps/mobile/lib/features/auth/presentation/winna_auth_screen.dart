import 'package:flutter/material.dart';

import '../data/winna_auth_service.dart';

const _authBlue = Color(0xFF20BFFF);
const _authPanel = Color(0xFFF3F6FA);

class WinnaAuthScreen extends StatefulWidget {
  const WinnaAuthScreen({super.key});

  @override
  State<WinnaAuthScreen> createState() => _WinnaAuthScreenState();
}

enum _AuthMode { login, register, verify, forgot, reset }

class _WinnaAuthScreenState extends State<WinnaAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _auth = WinnaAuthService();
  _AuthMode _mode = _AuthMode.login;
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _code.dispose();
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

  String? _passwordValidator(String? value) {
    final error = _required(value, 'a password', min: 12);
    if (error != null) return error;
    return value!.length <= 128 ? null : 'Password must be 128 characters or fewer.';
  }

  Future<void> _register() => _run(() async {
    await _auth.register(email: _email.text, password: _password.text,
      displayName: _name.text, username: _username.text);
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
      _mode = _AuthMode.login;
      _notice = 'Email verified. You can now sign in.';
      _password.clear();
      _code.clear();
    });
  });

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
    final isVerify = _mode == _AuthMode.verify;
    final isForgot = _mode == _AuthMode.forgot;
    final isReset = _mode == _AuthMode.reset;
    final isLogin = _mode == _AuthMode.login;
    final title = isVerify ? 'Verify your email'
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
                isVerify ? 'Enter the six-digit code sent to your email address.'
                : isReset ? 'Enter the code sent to your email and your new password.'
                : isForgot ? 'We will send a password reset code if the account is registered.'
                : isRegister ? 'Join WINNA to message, share and connect.'
                : 'Sign in to access your account and Inbox.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              if (isRegister) ...[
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
              ],
              if (!isReset) _field(_email, 'Email address',
                keyboard: TextInputType.emailAddress, validator: _emailValidator),
              if (isVerify || isReset) ...[
                const SizedBox(height: 12),
                _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                  validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                    ? null : 'Enter the six-digit code.'),
              ],
              if (!isVerify && !isForgot) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password, obscureText: _hidePassword,
                  validator: _passwordValidator,
                  decoration: InputDecoration(
                    labelText: 'Password (12–128 characters)', filled: true, fillColor: _authPanel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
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
              FilledButton(
                onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register
                  : isForgot ? _requestReset : isReset ? _resetPassword : _login),
                style: FilledButton.styleFrom(backgroundColor: _authBlue,
                  foregroundColor: const Color(0xFF07111F),
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(isVerify ? 'Verify email' : isRegister ? 'Create account'
                    : isForgot ? 'Send reset code' : isReset ? 'Update password' : 'Log in'),
              ),
              const SizedBox(height: 12),
              if (isLogin)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.forgot; _error = null; _notice = null;
                }), child: const Text('Forgot password?')),
              if (!isVerify && !isForgot && !isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                  _error = null; _notice = null;
                }), child: Text(isRegister ? 'Already have an account? Log in' : 'New to WINNA? Create an account')),
              if (isVerify)
                TextButton(onPressed: _busy ? null : _resendCode,
                  child: const Text('Resend verification code')),
              if (isForgot || isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.login; _error = null; _notice = null; _code.clear(); _password.clear();
                }), child: const Text('Back to log in')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('Continue exploring as guest')),
            ],
          )),
        ),
      ))),
    );
  }
}
).hasMatch(value.trim())
        ? null : 'Enter a valid email address.';
  }

  String? _passwordValidator(String? value) {
    final error = _required(value, 'a password', min: 12);
    if (error != null) return error;
    return value!.length <= 128 ? null : 'Password must be 128 characters or fewer.';
  }

  Future<void> _register() => _run(() async {
    await _auth.register(email: _email.text, password: _password.text,
      displayName: _name.text, username: _username.text);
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
      _mode = _AuthMode.login;
      _notice = 'Email verified. You can now sign in.';
      _password.clear();
      _code.clear();
    });
  });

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
    final isVerify = _mode == _AuthMode.verify;
    final isForgot = _mode == _AuthMode.forgot;
    final isReset = _mode == _AuthMode.reset;
    final isLogin = _mode == _AuthMode.login;
    final title = isVerify ? 'Verify your email'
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
                isVerify ? 'Enter the six-digit code sent to your email address.'
                : isReset ? 'Enter the code sent to your email and your new password.'
                : isForgot ? 'We will send a password reset code if the account is registered.'
                : isRegister ? 'Join WINNA to message, share and connect.'
                : 'Sign in to access your account and Inbox.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              if (isRegister) ...[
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
              ],
              if (!isReset) _field(_email, 'Email address',
                keyboard: TextInputType.emailAddress, validator: _emailValidator),
              if (isVerify || isReset) ...[
                const SizedBox(height: 12),
                _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                  validator: (v) => RegExp(r'^\\d{6}$').hasMatch(v?.trim() ?? '')
                    ? null : 'Enter the six-digit code.'),
              ],
              if (!isVerify && !isForgot) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password, obscureText: _hidePassword,
                  validator: _passwordValidator,
                  decoration: InputDecoration(
                    labelText: 'Password (12–128 characters)', filled: true, fillColor: _authPanel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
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
              FilledButton(
                onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register
                  : isForgot ? _requestReset : isReset ? _resetPassword : _login),
                style: FilledButton.styleFrom(backgroundColor: _authBlue,
                  foregroundColor: const Color(0xFF07111F),
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(isVerify ? 'Verify email' : isRegister ? 'Create account'
                    : isForgot ? 'Send reset code' : isReset ? 'Update password' : 'Log in'),
              ),
              const SizedBox(height: 12),
              if (isLogin)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.forgot; _error = null; _notice = null;
                }), child: const Text('Forgot password?')),
              if (!isVerify && !isForgot && !isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                  _error = null; _notice = null;
                }), child: Text(isRegister ? 'Already have an account? Log in' : 'New to WINNA? Create an account')),
              if (isVerify)
                TextButton(onPressed: _busy ? null : _resendCode,
                  child: const Text('Resend verification code')),
              if (isForgot || isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.login; _error = null; _notice = null; _code.clear(); _password.clear();
                }), child: const Text('Back to log in')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('Continue exploring as guest')),
            ],
          )),
        ),
      ))),
    );
  }
}
).hasMatch(v?.trim() ?? '')
                    ? null : 'Enter the six-digit code.'),
              ],
              if (!isVerify && !isForgot) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password, obscureText: _hidePassword,
                  validator: _passwordValidator,
                  decoration: InputDecoration(
                    labelText: 'Password (12–128 characters)', filled: true, fillColor: _authPanel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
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
              FilledButton(
                onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register
                  : isForgot ? _requestReset : isReset ? _resetPassword : _login),
                style: FilledButton.styleFrom(backgroundColor: _authBlue,
                  foregroundColor: const Color(0xFF07111F),
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(isVerify ? 'Verify email' : isRegister ? 'Create account'
                    : isForgot ? 'Send reset code' : isReset ? 'Update password' : 'Log in'),
              ),
              const SizedBox(height: 12),
              if (isLogin)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.forgot; _error = null; _notice = null;
                }), child: const Text('Forgot password?')),
              if (!isVerify && !isForgot && !isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                  _error = null; _notice = null;
                }), child: Text(isRegister ? 'Already have an account? Log in' : 'New to WINNA? Create an account')),
              if (isVerify)
                TextButton(onPressed: _busy ? null : _resendCode,
                  child: const Text('Resend verification code')),
              if (isForgot || isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.login; _error = null; _notice = null; _code.clear(); _password.clear();
                }), child: const Text('Back to log in')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('Continue exploring as guest')),
            ],
          )),
        ),
      ))),
    );
  }
}
).hasMatch(value.trim())
        ? null : 'Enter a valid email address.';
  }

  String? _passwordValidator(String? value) {
    final error = _required(value, 'a password', min: 12);
    if (error != null) return error;
    return value!.length <= 128 ? null : 'Password must be 128 characters or fewer.';
  }

  Future<void> _register() => _run(() async {
    await _auth.register(email: _email.text, password: _password.text,
      displayName: _name.text, username: _username.text);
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
      _mode = _AuthMode.login;
      _notice = 'Email verified. You can now sign in.';
      _password.clear();
      _code.clear();
    });
  });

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
    final isVerify = _mode == _AuthMode.verify;
    final isForgot = _mode == _AuthMode.forgot;
    final isReset = _mode == _AuthMode.reset;
    final isLogin = _mode == _AuthMode.login;
    final title = isVerify ? 'Verify your email'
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
                isVerify ? 'Enter the six-digit code sent to your email address.'
                : isReset ? 'Enter the code sent to your email and your new password.'
                : isForgot ? 'We will send a password reset code if the account is registered.'
                : isRegister ? 'Join WINNA to message, share and connect.'
                : 'Sign in to access your account and Inbox.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              if (isRegister) ...[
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
              ],
              if (!isReset) _field(_email, 'Email address',
                keyboard: TextInputType.emailAddress, validator: _emailValidator),
              if (isVerify || isReset) ...[
                const SizedBox(height: 12),
                _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                  validator: (v) => RegExp(r'^\\d{6}$').hasMatch(v?.trim() ?? '')
                    ? null : 'Enter the six-digit code.'),
              ],
              if (!isVerify && !isForgot) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password, obscureText: _hidePassword,
                  validator: _passwordValidator,
                  decoration: InputDecoration(
                    labelText: 'Password (12–128 characters)', filled: true, fillColor: _authPanel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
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
              FilledButton(
                onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register
                  : isForgot ? _requestReset : isReset ? _resetPassword : _login),
                style: FilledButton.styleFrom(backgroundColor: _authBlue,
                  foregroundColor: const Color(0xFF07111F),
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(isVerify ? 'Verify email' : isRegister ? 'Create account'
                    : isForgot ? 'Send reset code' : isReset ? 'Update password' : 'Log in'),
              ),
              const SizedBox(height: 12),
              if (isLogin)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.forgot; _error = null; _notice = null;
                }), child: const Text('Forgot password?')),
              if (!isVerify && !isForgot && !isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                  _error = null; _notice = null;
                }), child: Text(isRegister ? 'Already have an account? Log in' : 'New to WINNA? Create an account')),
              if (isVerify)
                TextButton(onPressed: _busy ? null : _resendCode,
                  child: const Text('Resend verification code')),
              if (isForgot || isReset)
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _mode = _AuthMode.login; _error = null; _notice = null; _code.clear(); _password.clear();
                }), child: const Text('Back to log in')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('Continue exploring as guest')),
            ],
          )),
        ),
      ))),
    );
  }
}
