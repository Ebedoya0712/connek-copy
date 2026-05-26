import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/services/biometric_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BiometricAuthGuard extends ConsumerStatefulWidget {
  final Widget child;
  const BiometricAuthGuard({super.key, required this.child});

  @override
  ConsumerState<BiometricAuthGuard> createState() => _BiometricAuthGuardState();
}

/// Session-level flag so biometrics only runs once per app launch.
/// Using a static instead of a provider avoids the "modify during build" error.
bool _sessionAuthenticated = false;

class _BiometricAuthGuardState extends ConsumerState<BiometricAuthGuard> {
  bool _isAuthenticated = _sessionAuthenticated;
  bool _isChecking = !_sessionAuthenticated;

  @override
  void initState() {
    super.initState();
    if (!_sessionAuthenticated) {
      _checkBiometrics();
    }
  }

  Future<void> _checkBiometrics() async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        _pass();
        return;
      }

      final service = ref.read(biometricServiceProvider);
      final enabled = await service.isBiometricEnabled();

      if (!enabled) {
        _pass();
        return;
      }

      final available = await service.isBiometricAvailable();
      if (!available) {
        await service.setBiometricEnabled(false);
        _pass();
        return;
      }

      _authenticate();
    } catch (e) {
      debugPrint('BiometricAuthGuard: check failed — bypassing: $e');
      _pass();
    }
  }

  void _pass() {
    _sessionAuthenticated = true;
    if (mounted) {
      setState(() {
        _isAuthenticated = true;
        _isChecking = false;
      });
    }
  }

  Future<void> _authenticate() async {
    try {
      final service = ref.read(biometricServiceProvider);
      final authenticated = await service.authenticate();

      if (authenticated) {
        _pass();
      } else if (mounted) {
        setState(() {
          _isAuthenticated = false;
          _isChecking = false;
        });
      }
    } catch (e) {
      debugPrint('BiometricAuthGuard: authenticate failed — bypassing: $e');
      _pass();
    }
  }

  @override
  Widget build(BuildContext context) {
    // While checking, show the child directly — no blocking overlay.
    if (_isChecking) {
      return widget.child;
    }

    if (!_isAuthenticated) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(HugeIcons.strokeRoundedFingerPrint, size: 80, color: CkColors.neutral0),
              const SizedBox(height: 20),
              Text(
                'Autenticación Requerida',
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 24),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _authenticate,
                child: const Text('Intentar de nuevo'),
              ),
            ],
          ),
        ),
      );
    }

    return widget.child;
  }
}
