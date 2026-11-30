import 'package:flutter/material.dart';

import '../data/winna_auth_service.dart';

const _authBlue = Color(0xFF20BFFF);
const _authPanel = Color(0xFF151F35);

class WinnaAuthScreen extends StatefulWidget {
  const WinnaAuthScreen({super.key});

  @override
  State<WinnaAuthScreen> createState() => _WinnaAuthScreenState();
}

enum _AuthMode { login, register, verify }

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
      if (authenticated) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    await _run(() async {
      await _auth.register(
        email: _email.text,
        password: _password.text,
        displayName: _name.text,
        username: _username.text,
      );
      if (!mounted) return;
      setState(() {
        _mode = _AuthMode.verify;
        _notice = 'A six-digit verification code has been sent to your email. It expires after 10 minutes.';
      });
    });
  }

  Future<void> _verify() async {
    await _run(() async {
      await _auth.verifyEmail(email: _email.text, code: _code.text);
      if (!mounted) return;
      setState(() {
        _mode = _AuthMode.login;
        _notice = 'Email verified. You can now sign in.';
        _password.clear();
        _code.clear();
      });
    });
  }

  Future<void> _login() => _run(
    () => _auth.login(email: _email.text, password: _password.text),
    authenticated: true,
  );

  Future<void> _resendCode() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Enter your email address first.');
      return;
    }
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      await _auth.resendVerification(email: _email.text);
      if (mounted) setState(() => _notice = 'If this account still needs verification, a new code will be sent.');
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

  @override
  Widget build(BuildContext context) {
    final isRegister = _mode == _AuthMode.register;
    final isVerify = _mode == _AuthMode.verify;
    final title = isVerify ? 'Verify your email' : isRegister ? 'Create your WINNA account' : 'Welcome back';
    return Scaffold(
      appBar: AppBar(
        title: const Text('WINNA Account'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.account_circle_outlined, size: 62, color: _authBlue),
                    const SizedBox(height: 14),
                    Text(title, textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text(
                      isVerify
                        ? 'Enter the six-digit code sent to your email address.'
                        : isRegister
                          ? 'Join WINNA to message, share and connect.'
                          : 'Sign in to access your account and Inbox.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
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
                        return RegExp(r'^[a-zA-Z0-9_]+
                      const SizedBox(height: 12),
                    ],
                    _field(_email, 'Email address', keyboard: TextInputType.emailAddress,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Enter your email address.';
                        if (v.trim().length > 320) return 'Email address is too long.';
                        return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim())
                          ? null : 'Enter a valid email address.';
                      }),
                    if (!isVerify) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        validator: (v) {
                          final error = _required(v, 'a password', min: 12);
                          if (error != null) return error;
                          return v!.length <= 128 ? null : 'Password must be 128 characters or fewer.';
                        },
                        decoration: InputDecoration(
                          labelText: 'Password (at least 12 characters)',
                          filled: true,
                          fillColor: _authPanel,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                      ),
                    ],
                    if (isVerify) ...[
                      const SizedBox(height: 12),
                      _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                        validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                          ? null : 'Enter the six-digit code.'),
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
                      onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register : _login),
                      style: FilledButton.styleFrom(
                        backgroundColor: _authBlue,
                        foregroundColor: const Color(0xFF07111F),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isVerify ? 'Verify email' : isRegister ? 'Create account' : 'Log in'),
                    ),
                    const SizedBox(height: 12),
                    if (!isVerify)
                      TextButton(
                        onPressed: _busy ? null : () => setState(() {
                          _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                          _error = null;
                          _notice = null;
                        }),
                        child: Text(isRegister
                          ? 'Already have an account? Log in'
                          : 'New to WINNA? Create an account'),
                      ),
                    if (isVerify)
                      TextButton(
                        onPressed: _busy ? null : _resendCode,
                        child: const Text('Resend verification code'),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                      child: const Text('Continue exploring as guest'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: _authPanel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
).hasMatch(v.trim())
                          ? null : 'Use letters, numbers and underscores only.';
                      }),
                      const SizedBox(height: 12),
                    ],
                    _field(_email, 'Email address', keyboard: TextInputType.emailAddress,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Enter your email address.';
                        return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim())
                          ? null : 'Enter a valid email address.';
                      }),
                    if (!isVerify) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        validator: (v) => _required(v, 'a password', min: 12),
                        decoration: InputDecoration(
                          labelText: 'Password (at least 12 characters)',
                          filled: true,
                          fillColor: _authPanel,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                      ),
                    ],
                    if (isVerify) ...[
                      const SizedBox(height: 12),
                      _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                        validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                          ? null : 'Enter the six-digit code.'),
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
                      onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register : _login),
                      style: FilledButton.styleFrom(
                        backgroundColor: _authBlue,
                        foregroundColor: const Color(0xFF07111F),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isVerify ? 'Verify email' : isRegister ? 'Create account' : 'Log in'),
                    ),
                    const SizedBox(height: 12),
                    if (!isVerify)
                      TextButton(
                        onPressed: _busy ? null : () => setState(() {
                          _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                          _error = null;
                          _notice = null;
                        }),
                        child: Text(isRegister
                          ? 'Already have an account? Log in'
                          : 'New to WINNA? Create an account'),
                      ),
                    if (isVerify)
                      TextButton(
                        onPressed: _busy ? null : _resendCode,
                        child: const Text('Resend verification code'),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                      child: const Text('Continue exploring as guest'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: _authPanel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
).hasMatch(v.trim())
                          ? null : 'Use letters, numbers and underscores only.';
                      }),
                      const SizedBox(height: 12),
                    ],
                    _field(_email, 'Email address', keyboard: TextInputType.emailAddress,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Enter your email address.';
                        if (v.trim().length > 320) return 'Email address is too long.';
                        return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim())
                          ? null : 'Enter a valid email address.';
                      }),
                    if (!isVerify) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        validator: (v) {
                          final error = _required(v, 'a password', min: 12);
                          if (error != null) return error;
                          return v!.length <= 128 ? null : 'Password must be 128 characters or fewer.';
                        },
                        decoration: InputDecoration(
                          labelText: 'Password (at least 12 characters)',
                          filled: true,
                          fillColor: _authPanel,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                      ),
                    ],
                    if (isVerify) ...[
                      const SizedBox(height: 12),
                      _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                        validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                          ? null : 'Enter the six-digit code.'),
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
                      onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register : _login),
                      style: FilledButton.styleFrom(
                        backgroundColor: _authBlue,
                        foregroundColor: const Color(0xFF07111F),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isVerify ? 'Verify email' : isRegister ? 'Create account' : 'Log in'),
                    ),
                    const SizedBox(height: 12),
                    if (!isVerify)
                      TextButton(
                        onPressed: _busy ? null : () => setState(() {
                          _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                          _error = null;
                          _notice = null;
                        }),
                        child: Text(isRegister
                          ? 'Already have an account? Log in'
                          : 'New to WINNA? Create an account'),
                      ),
                    if (isVerify)
                      TextButton(
                        onPressed: _busy ? null : _resendCode,
                        child: const Text('Resend verification code'),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                      child: const Text('Continue exploring as guest'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: _authPanel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
).hasMatch(v.trim())
                          ? null : 'Use letters, numbers and underscores only.';
                      }),
                      const SizedBox(height: 12),
                    ],
                    _field(_email, 'Email address', keyboard: TextInputType.emailAddress,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Enter your email address.';
                        return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim())
                          ? null : 'Enter a valid email address.';
                      }),
                    if (!isVerify) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        validator: (v) => _required(v, 'a password', min: 12),
                        decoration: InputDecoration(
                          labelText: 'Password (at least 12 characters)',
                          filled: true,
                          fillColor: _authPanel,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                      ),
                    ],
                    if (isVerify) ...[
                      const SizedBox(height: 12),
                      _field(_code, 'Six-digit code', keyboard: TextInputType.number,
                        validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '')
                          ? null : 'Enter the six-digit code.'),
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
                      onPressed: _busy ? null : (isVerify ? _verify : isRegister ? _register : _login),
                      style: FilledButton.styleFrom(
                        backgroundColor: _authBlue,
                        foregroundColor: const Color(0xFF07111F),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isVerify ? 'Verify email' : isRegister ? 'Create account' : 'Log in'),
                    ),
                    const SizedBox(height: 12),
                    if (!isVerify)
                      TextButton(
                        onPressed: _busy ? null : () => setState(() {
                          _mode = isRegister ? _AuthMode.login : _AuthMode.register;
                          _error = null;
                          _notice = null;
                        }),
                        child: Text(isRegister
                          ? 'Already have an account? Log in'
                          : 'New to WINNA? Create an account'),
                      ),
                    if (isVerify)
                      TextButton(
                        onPressed: _busy ? null : _resendCode,
                        child: const Text('Resend verification code'),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                      child: const Text('Continue exploring as guest'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboard,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: _authPanel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
