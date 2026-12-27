/// Keeps the app locked behind the phone's own fingerprint, face or screen PIN:
/// when it opens, and when it comes back after a while in the background. The
/// screens stay underneath, so a half-filled form is not lost.
library;

import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../app_state.dart';
import 'theme.dart';

// Time away before the app locks again. Long enough for taking a photo with the camera.
const _lockAfter = Duration(minutes: 2);

class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  final _auth = LocalAuthentication();
  bool _locked = true;
  bool _secured = false;
  bool _prompting = false;
  String? _message;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _start() async {
    // True when the phone has a screen lock (PIN, pattern, password) or a fingerprint or face set up.
    final secured = await _auth.isDeviceSupported();
    if (!mounted) return;
    AppScope.read(context).setDeviceSecured(secured);
    setState(() => _secured = secured);
    if (secured) {
      await _unlock();
    } else {
      setState(() => _locked = false); // nothing to unlock with; the home screen asks for a screen lock
    }
  }

  Future<void> _unlock() async {
    if (_prompting) return;
    _prompting = true;
    setState(() => _message = null);
    try {
      final ok = await _auth.authenticate(localizedReason: 'Unlock LHMIS', persistAcrossBackgrounding: true);
      if (mounted && ok) setState(() => _locked = false);
    } on LocalAuthException catch (error) {
      if (!mounted) return;
      if (error.code == LocalAuthExceptionCode.noCredentialsSet) {
        setState(() => _locked = false);
      } else if (error.code != LocalAuthExceptionCode.userCanceled &&
          error.code != LocalAuthExceptionCode.systemCanceled) {
        setState(() => _message = 'Could not unlock. Try again.');
      }
    } finally {
      _prompting = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _leftAt ??= DateTime.now();
    if (state == AppLifecycleState.resumed) {
      final leftAt = _leftAt;
      _leftAt = null;
      if (_secured && !_locked && leftAt != null && DateTime.now().difference(leftAt) > _lockAfter) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_locked)
        Positioned.fill(
          child: Material(
            color: Brand.primary,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset('assets/logo.webp', width: 240, semanticLabel: 'The LightHOUSE'),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'LHMIS is locked',
                      style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    if (_message != null) ...[
                      const SizedBox(height: 8),
                      Text(_message!, style: const TextStyle(color: Brand.primaryLight, fontSize: 15)),
                    ],
                    const SizedBox(height: 24),
                    if (_secured)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Brand.primary),
                        onPressed: _unlock,
                        icon: const Icon(Icons.lock_open),
                        label: const Text('Unlock'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
