import 'package:flutter/material.dart';

import '../app_state.dart';
import '../services/api.dart';
import '../services/auth.dart';
import 'theme.dart';
import 'widgets.dart';

/// Shown after signing in with a temporary password (a new account, or one an
/// administrator reset): the person chooses their own before using the app.
class ChoosePasswordScreen extends StatefulWidget {
  const ChoosePasswordScreen({super.key});

  @override
  State<ChoosePasswordScreen> createState() => _ChoosePasswordScreenState();
}

class _ChoosePasswordScreenState extends State<ChoosePasswordScreen> {
  static const _minimum = 5;
  final _temporary = TextEditingController();
  final _chosen = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _temporary.dispose();
    _chosen.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    final user = app.user;
    if (user == null) return;
    final temporary = app.temporaryPassword ?? _temporary.text;
    final chosen = _chosen.text;
    String? problem;
    if (temporary.isEmpty) {
      problem = 'Enter the temporary password you were given.';
    } else if (chosen.length < _minimum) {
      problem = 'Your new password needs at least $_minimum characters.';
    } else if (chosen != _confirm.text) {
      problem = 'The two new passwords do not match.';
    } else if (chosen == temporary) {
      problem = 'Choose a password different from the temporary one.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final changed = await app.auth.changePassword(user, temporary, chosen);
      app.passwordChanged(changed);
      await app.tryRefreshReference(); // the pick-lists, now that the app may fetch them
    } on OfflineError {
      setState(() => _error = 'Changing your password needs a connection. Connect and try again.');
    } on SignedOutError catch (error) {
      setState(() => _error = error.message);
    } on ServerError catch (error) {
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await AppScope.read(context).leave(wipe: true);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final user = app.user;
    final askTemporary = app.temporaryPassword == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Choose your password'), automaticallyImplyLeading: false),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            InfoBanner(
              tone: Tone.info,
              title: 'Welcome${user == null ? '' : ', ${user.firstName}'}',
              message: 'You signed in with a temporary password. Choose your own to continue; '
                  'you will use it on the app and the website.',
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[InfoBanner(tone: Tone.error, message: _error!), const SizedBox(height: 16)],
            if (askTemporary) ...[
              const FieldLabel('Temporary password', required: true),
              TextField(
                controller: _temporary,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
            ],
            const FieldLabel('New password', required: true),
            TextField(
              controller: _chosen,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(helperText: 'At least $_minimum characters'),
            ),
            const SizedBox(height: 16),
            const FieldLabel('Confirm new password', required: true),
            TextField(
              controller: _confirm,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: const Text('Save and continue'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _busy ? null : _signOut,
              style: TextButton.styleFrom(foregroundColor: Brand.stone700),
              child: const Text('Sign out'),
            ),
          ],
        ),
      ),
    );
  }
}
