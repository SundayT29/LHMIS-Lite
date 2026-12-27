/// What the screens share: who is signed in, the records on the phone, and the pick-lists.
library;

import 'package:flutter/material.dart';

import 'models/member.dart';
import 'services/api.dart';
import 'services/auth.dart';
import 'services/photos.dart';
import 'services/store.dart';
import 'services/sync.dart';

class AppState extends ChangeNotifier {
  AppState({Api? api, Auth? auth, Store? store, this.lostPhoto = recoverLostPhoto}) : api = api ?? Api() {
    this.auth = auth ?? Auth(this.api);
    this.store = store ?? Store();
  }

  final Api api;
  late final Auth auth;
  late final Store store;
  final Future<String?> Function() lostPhoto;

  bool loaded = false;

  /// The person signed in on this phone. Kept while they work offline, even
  /// if their session must be renewed.
  AppUser? user;

  /// False when the session has ended: capturing still works, syncing needs signing in again.
  bool sessionActive = false;
  List<LocalRecord> records = const [];
  List<SentEntry> sent = const [];
  Reference reference = const Reference();
  bool syncing = false;

  /// Whether the phone has a screen lock the app can use (null while checking).
  bool? deviceSecured;

  void setDeviceSecured(bool secured) {
    deviceSecured = secured;
    notifyListeners();
  }

  Future<void> load() async {
    user = await auth.savedUser();
    sessionActive = await auth.hasSession();
    await restorePhoto();
    await reload();
    loaded = true;
    notifyListeners();
  }

  /// Note which record the camera or gallery is open for (null when it is closed).
  Future<void> photoPickedFor(String? recordId) async {
    try {
      await store.setPhotoFor(recordId);
    } on Exception {
      // Only means a photo could not be restored if the phone closes the app now.
    }
  }

  /// If the phone closed the app while a photo was being taken, give the photo
  /// to the record it was for (kept as a draft before the camera opened).
  Future<void> restorePhoto() async {
    try {
      final id = await store.photoFor();
      if (id == null) return;
      await store.setPhotoFor(null);
      final photo = await lostPhoto();
      if (photo == null) return;
      final record = (await store.records()).where((record) => record.id == id).firstOrNull;
      if (record == null) {
        await deletePhoto(photo);
        return;
      }
      await store.save(record.copyWith(photo: photo));
      if (record.photo != null) await deletePhoto(record.photo!);
    } on Exception {
      // The record itself is safe; the photo can be taken again.
    }
  }

  Future<void> reload() async {
    records = await store.records();
    sent = await store.sent();
    reference = await store.reference();
    notifyListeners();
  }

  void signedIn(AppUser person) {
    user = person;
    sessionActive = true;
    notifyListeners();
  }

  /// The temporary password just typed at sign-in, kept in memory only, so
  /// the person is not asked for it twice when choosing their own.
  String? temporaryPassword;

  void passwordChanged(AppUser person) {
    user = person;
    temporaryPassword = null;
    notifyListeners();
  }

  void sessionEnded() {
    sessionActive = false;
    notifyListeners();
  }

  /// Sign out. With [wipe], everything the app holds is removed too.
  Future<void> leave({bool wipe = false}) async {
    await auth.signOut();
    if (wipe) await store.wipeAll();
    user = null;
    sessionActive = false;
    await reload();
  }

  /// Download the pick-lists; failures are not fatal (they come again at the next sync).
  Future<void> tryRefreshReference() async {
    try {
      reference = await downloadReference(api, auth, store);
      notifyListeners();
    } on Exception {
      // Offline or the server is busy: keep what the phone has.
    }
  }

  /// Shows short messages at the bottom of whichever screen is open.
  final messenger = GlobalKey<ScaffoldMessengerState>();

  void _say(String message) =>
      messenger.currentState?.showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 4)));

  /// Send what was submitted, quietly, when the phone can: right after Submit,
  /// when the connection comes back and when the app is opened. Drafts are
  /// never sent. Without a connection it simply waits for the next chance.
  Future<void> sendSubmitted() async {
    if (syncing || user == null || !sessionActive || user!.mustChangePassword) return;
    if (!records.any((r) => r.state == RecordState.ready || r.state == RecordState.photoWaiting)) return;
    try {
      final summary = await sync();
      final parts = [
        if (summary.sent > 0) '${summary.sent} sent to the website',
        if (summary.needsFixing > 0) '${summary.needsFixing} need fixing',
      ];
      if (parts.isNotEmpty) _say(parts.join(' · '));
    } on SignedOutError catch (error) {
      if (error.removesData) {
        await leave(wipe: true);
        _say('${error.message} The records on this phone have been removed.');
      } else {
        sessionEnded();
        _say('Sign in again to send what you submitted. It is kept on the phone.');
      }
    }
  }

  /// Send the submitted records. Throws SignedOutError when the person must sign in again.
  Future<SyncSummary> sync() async {
    syncing = true;
    notifyListeners();
    try {
      return await runSync(ServerSync(api, auth, store));
    } finally {
      syncing = false;
      await reload();
    }
  }
}

/// Gives the screens the app state, rebuilding them when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Without rebuilding when it changes (for event handlers).
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
