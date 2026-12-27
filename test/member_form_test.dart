import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lhmis/app_state.dart';
import 'package:lhmis/models/member.dart';
import 'package:lhmis/services/api.dart';
import 'package:lhmis/services/store.dart';
import 'package:lhmis/ui/member_form_screen.dart';
import 'package:lhmis/ui/theme.dart';

/// Keeps records in memory instead of the phone's encrypted database.
class MemoryStore extends Store {
  final Map<String, LocalRecord> kept = {};
  String? photoRecord;

  @override
  Future<void> save(LocalRecord record) async => kept[record.id] = record;
  @override
  Future<void> remove(String id) async => kept.remove(id);
  @override
  Future<List<LocalRecord>> records() async => kept.values.toList();
  @override
  Future<List<SentEntry>> sent() async => const [];
  @override
  Future<Reference> reference() async => const Reference();
  @override
  Future<void> setPhotoFor(String? recordId) async => photoRecord = recordId;
  @override
  Future<String?> photoFor() async => photoRecord;
}

LocalRecord submitted({RecordState state = RecordState.ready, List<SyncProblem> problems = const []}) => LocalRecord(
  id: 'r-1',
  state: state,
  owner: 'collector@example.com',
  values: emptyMember().set('first_name', 'Ada').set('surname', 'Obi'),
  problems: problems,
  createdAt: DateTime(2026, 12, 27),
  updatedAt: DateTime(2026, 12, 27),
);

void main() {
  late MemoryStore store;

  /// Open the form from a page behind it, as the home screen does.
  Future<void> openForm(WidgetTester tester, {LocalRecord? existing}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    store = MemoryStore();
    if (existing != null) store.kept[existing.id] = existing;
    final app = AppState(store: store)
      ..user = AppUser.fromJson(const {
        'email': 'collector@example.com',
        'first_name': 'Test',
        'last_name': 'Collector',
        'role': 'user',
      });
    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => MemberFormScreen(existing: existing))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder firstName() => find.byType(TextField).first;

  Future<void> discard(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
  }

  testWidgets('the form ends with a prayer request, which is kept with the record', (tester) async {
    await openForm(tester);
    final label = find.text('Anything we can pray about?');
    await tester.scrollUntilVisible(label, 300, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(ListView), const Offset(0, -2000)); // to the very end
    await tester.pumpAndSettle();
    expect(find.text('PRAYER REQUEST'), findsOneWidget);
    expect(tester.getTopLeft(label).dy, greaterThan(tester.getTopLeft(find.text('Remarks')).dy));

    await tester.enterText(find.byType(TextField).last, 'Healing for her mother');
    await tester.tap(find.text('Save as draft'));
    await tester.pumpAndSettle();
    expect(store.kept.values.single.values['prayer_request'], 'Healing for her mother');
  });

  group('keeping what is typed', () {
    testWidgets('a moment after typing, as one draft', (tester) async {
      await openForm(tester);
      await tester.enterText(firstName(), 'Ad');
      expect(store.kept, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      await tester.enterText(firstName(), 'Ada');
      await tester.pump(const Duration(seconds: 2));
      final record = store.kept.values.single;
      expect(record.state, RecordState.draft);
      expect(record.values['first_name'], 'Ada');

      // Saving afterwards updates that same draft.
      await tester.tap(find.text('Save as draft'));
      await tester.pumpAndSettle();
      expect(store.kept.keys.single, record.id);
    });

    testWidgets('at once when the app is left', (tester) async {
      await openForm(tester);
      await tester.enterText(firstName(), 'Ada');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(store.kept.values.single.values['first_name'], 'Ada');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('nothing is kept when nothing was entered', (tester) async {
      await openForm(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(store.kept, isEmpty);
    });

    testWidgets('discarding a new person leaves nothing behind', (tester) async {
      await openForm(tester);
      await tester.enterText(firstName(), 'Ada');
      await tester.pump(const Duration(seconds: 2));
      await discard(tester);
      expect(store.kept, isEmpty);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a submitted record is held back while edited, and restored if discarded', (tester) async {
      await openForm(tester, existing: submitted());
      await tester.enterText(firstName(), 'Adaeze');
      await tester.pump(const Duration(seconds: 2));
      expect(store.kept['r-1']!.state, RecordState.draft);
      await discard(tester);
      expect(store.kept['r-1']!.state, RecordState.ready);
      expect(store.kept['r-1']!.values['first_name'], 'Ada');
    });

    testWidgets('a refused record keeps its reasons', (tester) async {
      const problem = SyncProblem(field: 'email', message: 'not valid');
      await openForm(tester, existing: submitted(state: RecordState.needsFixing, problems: const [problem]));
      await tester.enterText(firstName(), 'Adaeze');
      await tester.pump(const Duration(seconds: 2));
      expect(store.kept['r-1']!.state, RecordState.needsFixing);
      expect(store.kept['r-1']!.problems.single.message, 'not valid');
      expect(store.kept['r-1']!.values['first_name'], 'Adaeze');
      await discard(tester);
    });
  });

  group('a photo taken while the phone closed the app', () {
    late File photo;
    setUp(() {
      store = MemoryStore();
      photo = File('${Directory.systemTemp.createTempSync('lhmis').path}/photo.jpg')..writeAsBytesSync([1]);
    });

    test('goes to the record it was for', () async {
      store.kept['r-1'] = submitted(state: RecordState.draft);
      store.photoRecord = 'r-1';
      await AppState(store: store, lostPhoto: () async => photo.path).restorePhoto();
      expect(store.kept['r-1']!.photo, photo.path);
      expect(store.photoRecord, isNull);
    });

    test('is removed when that record is gone', () async {
      store.photoRecord = 'r-1';
      await AppState(store: store, lostPhoto: () async => photo.path).restorePhoto();
      expect(photo.existsSync(), isFalse);
    });

    test('is not looked for otherwise, and a failure does not stop the app opening', () async {
      await AppState(store: store, lostPhoto: () => fail('should not look')).restorePhoto();
      store.photoRecord = 'r-1';
      await AppState(store: store, lostPhoto: () async => throw const FileSystemException('full')).restorePhoto();
    });
  });
}
