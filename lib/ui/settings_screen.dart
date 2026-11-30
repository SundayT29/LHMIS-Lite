import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../config.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _signOut() async {
    final app = AppScope.read(context);
    final unsent = app.records.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(
          unsent > 0
              ? '$unsent record(s) on this phone have not been sent and will be deleted. Sync first to keep them.'
              : 'The pick-lists and the Sent list are removed from this phone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Brand.red),
            child: Text(unsent > 0 ? 'Delete and sign out' : 'Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    await app.leave(wipe: true);
    navigator.popUntil((route) => route.isFirst); // the sign-in screen takes over
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: Brand.stone500)),
        SelectableText(value, style: const TextStyle(fontSize: 16, color: Brand.stone900)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final user = app.user;
    final updated = app.reference.updatedAt;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            title: 'Signed in',
            children: [
              _row('Name', user == null ? '—' : '${user.firstName} ${user.lastName}'),
              _row('Email', user?.email ?? '—'),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'This phone',
            children: [
              if (app.deviceSecured == false)
                const InfoBanner(
                  tone: Tone.warn,
                  title: 'No screen lock',
                  message: "Add a PIN or fingerprint in the phone's settings. LHMIS then locks itself when you leave it.",
                )
              else
                _row('App lock', "On: uses this phone's fingerprint, face or PIN"),
              _row('Records waiting', '${app.records.length}'),
              _row('Pick-lists updated', updated == null ? 'Not yet: sync once' : DateFormat('d MMM yyyy, HH:mm').format(updated)),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(title: 'About', children: [_row('Server', apiUrl), _row('App version', appVersion)]),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Brand.red, side: const BorderSide(color: Brand.red)),
            onPressed: _busy ? null : _signOut,
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
