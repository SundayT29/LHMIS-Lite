import 'package:flutter_test/flutter_test.dart';
import 'package:lhmis/models/member.dart';
import 'package:lhmis/services/api.dart';
import 'package:lhmis/services/auth.dart';
import 'package:lhmis/services/sync.dart';

var _counter = 0;

LocalRecord record(RecordState state, {String? photo}) {
  _counter++;
  return LocalRecord(
    id: 'id-$_counter',
    state: state,
    owner: 'collector@example.com',
    values: emptyMember().set('first_name', 'Person').set('surname', '$_counter'),
    photo: photo,
    createdAt: DateTime(2026, 11, 30),
    updatedAt: DateTime(2026, 11, 30),
  );
}

/// The sync steps without a phone or server.
class FakeSteps implements SyncSteps {
  FakeSteps(this.stored, {this.answer});

  final List<LocalRecord> stored;
  final SyncResult Function(String id)? answer;
  final List<List<String>> sentBatches = [];
  final Map<String, RecordState> states = {};
  final Map<String, List<SyncProblem>> problems = {};
  final List<String> uploaded = [];
  final List<String> sentNames = [];
  Object? referenceError;
  Object? Function(String id)? photoOutcome; // true, false, or an error to throw

  @override
  Future<List<LocalRecord>> records() async => stored;

  @override
  Future<void> refreshReference() async {
    if (referenceError != null) throw referenceError!;
  }

  @override
  Future<List<SyncResult>> sendMembers(List<Map<String, Object?>> members) async {
    final ids = [for (final member in members) member['id'] as String];
    sentBatches.add(ids);
    return [for (final id in ids) answer?.call(id) ?? SyncResult(id, 'saved')];
  }

  @override
  Future<bool> uploadPhoto(String id, String photo) async {
    uploaded.add(photo);
    final outcome = photoOutcome?.call(id) ?? true;
    if (outcome is bool) return outcome;
    throw outcome;
  }

  @override
  Future<void> setState(String id, RecordState state, [List<SyncProblem> problems = const []]) async {
    states[id] = state;
    this.problems[id] = problems;
  }

  @override
  Future<void> markSent(LocalRecord record, String name) async => sentNames.add(name);
}

void main() {
  test('sends only ready records, never drafts', () async {
    final ready = record(RecordState.ready);
    final steps = FakeSteps([ready, record(RecordState.draft)]);
    final summary = await runSync(steps);
    expect(steps.sentBatches, [
      [ready.id],
    ]);
    expect(steps.sentNames, hasLength(1));
    expect(summary.sent, 1);
    expect(summary.stoppedBecause, isNull);
  });

  test('sends in batches', () async {
    final steps = FakeSteps([for (var i = 0; i < batchSize + 3; i++) record(RecordState.ready)]);
    await runSync(steps);
    expect(steps.sentBatches.map((batch) => batch.length), [batchSize, 3]);
  });

  test('keeps a refused record on the phone as needing fixing, and sends the rest', () async {
    final good = record(RecordState.ready);
    final bad = record(RecordState.ready);
    final steps = FakeSteps(
      [good, bad],
      answer: (id) => id == bad.id
          ? SyncResult(id, 'invalid', const [SyncProblem(field: 'title', message: "'X' is not an available title")])
          : SyncResult(id, 'saved'),
    );
    final summary = await runSync(steps);
    expect(steps.states[bad.id], RecordState.needsFixing);
    expect(steps.problems[bad.id]!.single.field, 'title');
    expect(summary.sent, 1);
    expect(summary.needsFixing, 1);
  });

  test('treats a record the server already has as sent (a retry after a lost reply)', () async {
    final steps = FakeSteps([record(RecordState.ready)], answer: (id) => SyncResult(id, 'already_saved'));
    expect((await runSync(steps)).sent, 1);
  });

  test('sends the photo after the person is saved, then removes the record', () async {
    final withPhoto = record(RecordState.ready, photo: '/photos/a.jpg');
    final steps = FakeSteps([withPhoto]);
    final summary = await runSync(steps);
    expect(steps.states[withPhoto.id], RecordState.photoWaiting);
    expect(steps.uploaded, ['/photos/a.jpg']);
    expect(summary.sent, 1);
  });

  test('keeps the record while its photo is still to send', () async {
    final steps = FakeSteps([record(RecordState.ready, photo: '/photos/a.jpg')])..photoOutcome = (_) => false;
    final summary = await runSync(steps);
    expect(steps.sentNames, isEmpty);
    expect(summary.photosWaiting, 1);
  });

  test('retries photos left from an earlier sync without sending the person again', () async {
    final steps = FakeSteps([record(RecordState.photoWaiting, photo: '/photos/b.jpg')]);
    await runSync(steps);
    expect(steps.sentBatches, isEmpty);
    expect(steps.uploaded, ['/photos/b.jpg']);
    expect(steps.sentNames, hasLength(1));
  });

  test('stops when the connection drops, keeping what was done', () async {
    final first = record(RecordState.ready, photo: '/photos/1.jpg');
    final steps = FakeSteps([first, record(RecordState.ready, photo: '/photos/2.jpg')])
      ..photoOutcome = (_) => const OfflineError();
    final summary = await runSync(steps);
    expect(summary.photosWaiting, 2);
    expect(summary.stoppedBecause, contains('No connection'));
    expect(steps.states[first.id], RecordState.photoWaiting);
  });

  test('reports no connection before sending anything', () async {
    final steps = FakeSteps([record(RecordState.ready)])..referenceError = const OfflineError();
    final summary = await runSync(steps);
    expect(steps.sentBatches, isEmpty);
    expect(summary.stoppedBecause, contains('No connection'));
  });

  test('passes on a session that has ended, so the app can ask to sign in', () async {
    final steps = FakeSteps([record(RecordState.ready)])
      ..referenceError = const SignedOutError('Your session has ended.', 'ended');
    expect(runSync(steps), throwsA(isA<SignedOutError>()));
  });
}
