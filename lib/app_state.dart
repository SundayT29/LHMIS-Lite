/// What the screens share: who is signed in, the records on the phone, and the pick-lists.
library;

import 'package:flutter/widgets.dart';

import 'models/member.dart';
import 'services/api.dart';
import 'services/auth.dart';
import 'services/store.dart';
import 'services/sync.dart';

class AppState extends ChangeNotifier {
  AppState({Api? api, Auth? auth, Store? store}) : api = api ?? Api() {
    this.auth = auth ?? Auth(this.api);
    this.store = store ?? Store();
  }

  final Api api;
  late final Auth auth;
  late final Store store;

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
    await reload();
    loaded = true;
    notifyListeners();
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

  /// Send the ready records. Throws SignedOutError when the person must sign in again.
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
