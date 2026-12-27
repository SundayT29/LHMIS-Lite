import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../models/member.dart';
import '../services/auth.dart';
import '../services/sync.dart';
import 'member_form_screen.dart';
import 'settings_screen.dart';
import 'sign_in_screen.dart';
import 'theme.dart';
import 'widgets.dart';

const _order = [RecordState.needsFixing, RecordState.ready, RecordState.draft, RecordState.photoWaiting];

({String label, Tone tone}) _badge(RecordState state) => switch (state) {
  RecordState.needsFixing => (label: 'Needs fixing', tone: Tone.error),
  RecordState.ready => (label: 'Submitted, waiting to send', tone: Tone.info),
  RecordState.draft => (label: 'Draft', tone: Tone.neutral),
  RecordState.photoWaiting => (label: 'Photo to send', tone: Tone.warn),
};

String _when(DateTime time) {
  final local = time.toLocal();
  final now = DateTime.now();
  final clock = DateFormat.Hm().format(local);
  final today = local.year == now.year && local.month == now.month && local.day == now.day;
  return today ? 'today $clock' : '${DateFormat('d MMM').format(local)} $clock';
}

String _summaryText(SyncSummary summary) => [
  summary.sent > 0 ? '${summary.sent} sent to the website.' : 'Nothing new was sent.',
  if (summary.needsFixing > 0) '${summary.needsFixing} need fixing: open them to see why.',
  if (summary.photosWaiting > 0) '${summary.photosWaiting} photo(s) still to send: sync again later.',
  if (summary.stoppedBecause != null) 'Stopped: ${summary.stoppedBecause}',
].join('\n');

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _online = true;
  bool _showSent = false;
  StreamSubscription<List<ConnectivityResult>>? _network;
  Timer? _retry;
  final List<Timer> _afterReconnect = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Connectivity().checkConnectivity().then(_onNetwork);
    _network = Connectivity().onConnectivityChanged.listen(_onNetwork);
    // A send can fail on a weak or just-returned connection; while anything
    // submitted is still waiting, try again every minute.
    _retry = Timer.periodic(const Duration(minutes: 1), (_) => _send());
    // Anything submitted while the app was closed goes as soon as it opens.
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.read(context).sendSubmitted());
  }

  void _onNetwork(List<ConnectivityResult> results) {
    if (!mounted) return;
    final online = !results.every((result) => result == ConnectivityResult.none);
    final cameBack = online && !_online;
    setState(() => _online = online);
    if (cameBack) {
      // The connection is back: send what was submitted. Android reports the
      // network a moment before it can be used, so try again shortly after too.
      for (final timer in _afterReconnect) {
        timer.cancel();
      }
      _afterReconnect
        ..clear()
        ..addAll([for (final seconds in [3, 15]) Timer(Duration(seconds: seconds), _send)]);
      _send();
    }
  }

  void _send() {
    if (mounted && _online) AppScope.read(context).sendSubmitted();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) AppScope.read(context).sendSubmitted();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _network?.cancel();
    _retry?.cancel();
    for (final timer in _afterReconnect) {
      timer.cancel();
    }
    super.dispose();
  }

  Future<void> _message(String title, String text, {List<Widget>? actions}) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: actions ?? [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );

  void _openSignIn() =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SignInScreen(again: true)));

  Future<void> _sync() async {
    final app = AppScope.read(context);
    if (!app.sessionActive) {
      _openSignIn();
      return;
    }
    try {
      final summary = await app.sync();
      if (!mounted) return;
      await _message(summary.stoppedBecause != null ? 'Sync stopped' : 'Sync finished', _summaryText(summary));
    } on SignedOutError catch (error) {
      if (!mounted) return;
      if (error.removesData) {
        await app.leave(wipe: true);
        if (mounted) await _message('Signed out', '${error.message} The records on this phone have been removed.');
      } else {
        app.sessionEnded();
        await _message(
          'Sign in again',
          '${error.message} The records on this phone are kept.',
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _openSignIn();
              },
              child: const Text('Sign in'),
            ),
          ],
        );
      }
    }
  }

  void _open(LocalRecord record) {
    if (record.state == RecordState.photoWaiting) {
      _message(
        displayName(record.values),
        'This person is already on the website. Only their photo is still to send; tap Sync when you are online.',
      );
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => MemberFormScreen(existing: record)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final waiting = [...app.records]..sort((a, b) => _order.indexOf(a.state).compareTo(_order.indexOf(b.state)));
    final toSend = app.records
        .where((record) => record.state == RecordState.ready || record.state == RecordState.photoWaiting)
        .length;
    final drafts = app.records.where((record) => record.state == RecordState.draft).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('LHMIS'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          if (app.deviceSecured == false) ...[
            const InfoBanner(
              tone: Tone.warn,
              title: 'Set a screen lock',
              message:
                  "This phone has no screen lock, so anyone holding it can open LHMIS. Add a PIN or fingerprint in the phone's settings.",
            ),
            const SizedBox(height: 12),
          ],
          if (!app.sessionActive) ...[
            const InfoBanner(
              tone: Tone.info,
              title: 'Sign in again to sync',
              message: 'You can keep registering people. Sign in when you are online to send them.',
            ),
            const SizedBox(height: 12),
          ],
          _SyncCard(
            online: _online,
            toSend: toSend,
            drafts: drafts,
            lastSynced: app.reference.updatedAt,
            syncing: app.syncing,
            onSync: _sync,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberFormScreen())),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add newcomer'),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text('Waiting (${app.records.length})')),
              ButtonSegment(value: true, label: Text('Sent (${app.sent.length})')),
            ],
            selected: {_showSent},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => setState(() => _showSent = selection.first),
          ),
          const SizedBox(height: 12),
          if (!_showSent) ...[
            if (waiting.isEmpty) const _Empty('No one waiting. Tap Add newcomer to register someone.'),
            for (final record in waiting) _RecordTile(record: record, onTap: () => _open(record)),
          ] else ...[
            if (app.sent.isEmpty) const _Empty('People you send appear here for 90 days.'),
            for (final entry in app.sent)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Brand.stone200),
                ),
                child: ListTile(
                  leading: const Icon(Icons.check_circle, color: Brand.green),
                  title: Text(entry.name),
                  subtitle: Text('Sent ${_when(entry.sentAt)}'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SyncCard extends StatelessWidget {
  const _SyncCard({
    required this.online,
    required this.toSend,
    required this.drafts,
    required this.lastSynced,
    required this.syncing,
    required this.onSync,
  });

  final bool online;
  final int toSend;
  final int drafts;
  final DateTime? lastSynced;
  final bool syncing;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Brand.stone200),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.circle, size: 10, color: online ? Brand.green : Brand.stone300),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${online ? 'Online' : 'Offline'} · '
                '${lastSynced == null ? 'not synced yet' : 'last synced ${_when(lastSynced!)}'}',
                style: const TextStyle(color: Brand.stone700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '$toSend waiting to send · $drafts draft${drafts == 1 ? '' : 's'}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Brand.stone900),
        ),
        const SizedBox(height: 12),
        Tooltip(
          message: 'Submitted records send themselves when online; this sends them now. Drafts stay on the phone.',
          child: OutlinedButton.icon(
            onPressed: online && !syncing ? onSync : null,
            icon: syncing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload_outlined),
            label: Text(syncing ? 'Sending…' : (toSend > 0 ? 'Send $toSend now' : 'Sync')),
          ),
        ),
        if (!online) ...[
          const SizedBox(height: 6),
          const Text('Offline: submitted records will be sent when the connection is back.',
              style: TextStyle(color: Brand.stone500, fontSize: 13)),
        ],
      ],
    ),
  );
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.onTap});

  final LocalRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = _badge(record.state);
    final values = record.values;
    final initials = [
      values.text('first_name'),
      values.text('surname'),
    ].map((part) => (part ?? '').trim()).where((part) => part.isNotEmpty).map((part) => part[0]).join();
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Brand.stone200)),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: Brand.primaryLight,
          foregroundImage: record.photo == null ? null : FileImage(File(record.photo!)),
          child: Text(
            initials.isEmpty ? '?' : initials,
            style: const TextStyle(color: Brand.primaryDark, fontWeight: FontWeight.w700),
          ),
        ),
        title: Text(displayName(values), maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            StateBadge(label: badge.label, tone: badge.tone),
            const SizedBox(height: 4),
            if (record.state == RecordState.needsFixing && record.problems.isNotEmpty)
              Text(
                describeProblem(record.problems.first),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Brand.red, fontSize: 13),
              )
            else
              Text('Updated ${_when(record.updatedAt)}', style: const TextStyle(fontSize: 13)),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Brand.stone500, fontSize: 15)),
  );
}
