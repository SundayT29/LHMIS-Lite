import 'package:flutter/material.dart';

import '../app_state.dart';
import '../services/api.dart';
import 'theme.dart';
import 'widgets.dart';

/// Signing in. Shown first on a new phone, and opened from the home screen
/// when the session has ended ([again]): the records on the phone are kept.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.again = false});

  final bool again;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _email.text = AppScope.read(context).user?.email ?? '';
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Ask before removing records another person left waiting on this phone.
  Future<bool> _confirmTakeOver(int count, String? owner) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Records from another person'),
          content: Text(
            '$count record(s) captured by ${owner ?? 'someone else'} are waiting on this phone and have not been '
            'sent. If you continue they will be deleted. To keep them, cancel and let that person sign in and '
            'sync first.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: Brand.red),
              child: const Text('Delete and continue'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    final app = AppScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final person = await app.auth.signIn(_email.text, _password.text);
      final (count, owner) = await app.store.recordsOfOthers(person.email);
      if (count > 0) {
        if (!mounted || !await _confirmTakeOver(count, owner)) {
          await app.auth.signOut();
          return;
        }
        await app.store.deleteRecordsOfOthers(person.email);
      }
      if (person.mustChangePassword) {
        // A temporary password: the next screen asks for their own (the pick-lists come after).
        app.temporaryPassword = _password.text;
      } else {
        await app.tryRefreshReference(); // the pick-lists for working offline
      }
      app.signedIn(person);
      await app.reload();
      if (mounted && widget.again) Navigator.pop(context);
    } on OfflineError {
      setState(() => _error = 'Signing in needs a connection. Connect to the internet and try again.');
    } on ServerError catch (error) {
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.again ? AppBar(title: const Text('Sign in again')) : null,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
        children: [
          if (!widget.again) ...[
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset('assets/icon.png', width: 88, height: 88, excludeFromSemantics: true),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'LHMIS',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Brand.maroonDark),
            ),
            const SizedBox(height: 4),
            const Text(
              'Register newcomers, even without a connection.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Brand.stone500),
            ),
            const SizedBox(height: 28),
          ],
          if (widget.again) ...[
            const InfoBanner(
              tone: Tone.info,
              message: 'Your session ended. Sign in again to sync. The records on this phone are kept.',
            ),
            const SizedBox(height: 16),
          ],
          if (_error != null) ...[InfoBanner(tone: Tone.error, message: _error!), const SizedBox(height: 16)],
          const FieldLabel('Email'),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          const FieldLabel('Password'),
          TextField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.login),
            label: const Text('Sign in'),
          ),
          const SizedBox(height: 16),
          const Text(
            'Use your LHMIS website account. Signing in needs a connection; after that the app works offline. '
            'New here, or was your password reset? Sign in with the temporary password you were given, '
            'then choose your own.',
            style: TextStyle(fontSize: 13, color: Brand.stone500, height: 1.45),
          ),
        ],
      ),
    ),
  );
}
