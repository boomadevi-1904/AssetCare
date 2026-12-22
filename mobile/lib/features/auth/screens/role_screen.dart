import '../../../core/config/app_mode.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_gateway.dart';
import '../providers/auth_provider.dart';
import 'login_screen.dart';

class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});
  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  String? _role;
  @override
  Widget build(BuildContext context) {
    if (_role == 'admin') {
      return Scaffold(
        body: Column(
          children: [
            SafeArea(
              child: TextButton(
                onPressed: () => setState(() => _role = null),
                child: const Text('Choose role'),
              ),
            ),
            const Expanded(child: LoginScreen()),
          ],
        ),
      );
    }
    if (_role == 'technician') {
      return TechnicianLogin(onBack: () => setState(() => _role = null));
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'AssetCare',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const Text('Asset Inspection & Maintenance'),
                if (AppMode.demo)
                  const Text('Demo Mode · works entirely offline'),
                const SizedBox(height: 32),
                if (context.watch<AuthProvider>().needsReactivation)
                  const Text(
                    'Device reactivation required. Obtain a new admin-issued activation code. Your old PIN cannot reactivate this device.',
                  ),
                FilledButton(
                  onPressed: () => setState(() => _role = 'admin'),
                  child: const Text('Admin Login'),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => setState(() => _role = 'technician'),
                  child: Text(
                    context.watch<AuthProvider>().needsReactivation
                        ? 'Reactivate Technician'
                        : 'Technician Login',
                  ),
                ),
                if (context.watch<AuthProvider>().message != null)
                  Text(context.read<AuthProvider>().message!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TechnicianLogin extends StatefulWidget {
  const TechnicianLogin({super.key, required this.onBack});
  final VoidCallback onBack;
  @override
  State<TechnicianLogin> createState() => _TechnicianLoginState();
}

class _TechnicianLoginState extends State<TechnicianLogin> {
  final _phone = TextEditingController(),
      _code = TextEditingController(),
      _pin = TextEditingController(),
      _confirm = TextEditingController();
  String? _grant, _error;
  bool _working = false, _firstTime = false;
  @override
  void dispose() {
    for (final c in [_phone, _code, _pin, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final result = await context.read<AuthProvider>().verifyActivation(
        _phone.text,
        _code.text,
      );
      if (mounted) {
        setState(() {
          _grant = result['onboardingCredential'] as String;
          _code.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiFailure && e.status == 401
              ? 'Activation code is invalid, expired or unavailable. Ask ADMIN for a new code.'
              : e is ApiFailure
              ? e.message
              : 'Unable to verify. Check the entered values and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final saved = auth.registration;
    final registered = saved != null && _grant == null && !_firstTime;
    final phone = saved?['phoneNumber'] as String? ?? '';
    final masked = phone.length > 4
        ? '•••• ${phone.substring(phone.length - 4)}'
        : phone;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Technician Login'),
        leading: IconButton(
          onPressed: auth.busy || _working ? null : widget.onBack,
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (kIsWeb)
            const Text(
              'Technician device activation is Android-only. Chrome supports ADMIN development.',
            ),
          Text(
            _grant != null
                ? 'Set six-digit PIN'
                : registered
                ? 'Welcome Back — $masked'
                : auth.needsReactivation
                ? 'Device reactivation required'
                : 'Activate your account',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (!registered && _grant == null) ...[
            const Text(
              'Use the admin-issued activation code. This is not an SMS OTP.',
            ),
            TextField(
              controller: _phone,
              enabled: !_working,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone number with country code',
              ),
            ),
            TextField(
              controller: _code,
              enabled: !_working,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'Activation code'),
            ),
            FilledButton(
              onPressed: _working || kIsWeb ? null : _verify,
              child: const Text('Verify'),
            ),
          ] else ...[
            TextField(
              controller: _pin,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              maxLength: 6,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Six-digit PIN'),
            ),
            if (_grant != null) ...[
              TextField(
                controller: _confirm,
                obscureText: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Confirm PIN'),
              ),
              const Text(
                'Use six digits. Avoid repeated digits, sequences and easily guessed values.',
              ),
            ],
            FilledButton(
              onPressed: auth.busy
                  ? null
                  : () async {
                      if (!RegExp(r'^\d{6}$').hasMatch(_pin.text) ||
                          (_grant != null && _pin.text != _confirm.text)) {
                        setState(
                          () => _error =
                              'Enter six digits and matching confirmation.',
                        );
                        return;
                      }
                      if (_grant == null) {
                        await auth.unlockPin(_pin.text);
                      } else {
                        await auth.setPin(
                          _phone.text,
                          _grant!,
                          _pin.text,
                          _confirm.text,
                        );
                      }
                      if (mounted) {
                        _pin.clear();
                        _confirm.clear();
                      }
                    },
              child: Text(_grant != null ? 'Set PIN' : 'Login'),
            ),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Forgot PIN'),
                  content: const Text(
                    'Contact ADMIN for a one-time reset code. Reset revokes your previous device and sessions.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
              child: const Text('Forgot PIN'),
            ),
            if (registered)
              TextButton(
                onPressed: () => setState(() {
                  _grant = null;
                  _firstTime = true;
                }),
                child: const Text('Enter activation/reset code'),
              ),
          ],
          if (registered)
            TextButton(
              onPressed: auth.busy
                  ? null
                  : () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Remove local registration?'),
                          content: const Text(
                            'This removes this app’s device credential and biometric preference. It does not confirm server revocation. Contact ADMIN for remote revocation and a new activation code.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Remove locally'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await auth.removeLocalRegistration();
                      }
                    },
              child: const Text('Remove local registration'),
            ),
          if (auth.status == AuthStatus.locked)
            TextButton(
              onPressed: auth.logout,
              child: const Text('Logout / Switch Account'),
            ),
          if (auth.status == AuthStatus.locked && auth.biometricEnabled)
            OutlinedButton(
              onPressed: auth.unlockBiometrics,
              child: const Text('Use Biometrics'),
            ),
          if (_working || auth.busy)
            const Center(child: CircularProgressIndicator()),
          if (_error != null) Text(_error!),
          if (auth.message != null) Text(auth.message!),
        ],
      ),
    );
  }
}
