/// Sending the ready records to the server, only when the collector taps Sync.
///
/// Drafts are never sent. Ready records go in batches; the server answers for
/// each one, so a record that needs fixing stays on the phone with the reason
/// while the others go through. A record is sent with the id made on the
/// phone, so sending it again after a lost reply does not create a second
/// person. Once a person is saved their photo follows; when that is done too,
/// the record leaves the phone and its name goes on the Sent list.
library;

import 'dart:io';

import '../models/member.dart';
import 'api.dart';
import 'auth.dart';
import 'store.dart';

const int batchSize = 25;

class SyncSummary {
  int sent = 0;
  int needsFixing = 0;
  int photosWaiting = 0;

  /// Set when the sync stopped part-way (no connection, server error); what was done is kept.
  String? stoppedBecause;
}

/// The server's answer for one record.
class SyncResult {
  const SyncResult(this.id, this.status, [this.problems = const []]);

  factory SyncResult.fromJson(Map<String, dynamic> json) => SyncResult(
    json['id'] as String?,
    json['status'] as String,
    [for (final problem in (json['problems'] as List? ?? const [])) SyncProblem.fromJson(problem as Map<String, dynamic>)],
  );

  final String? id;

  /// saved, already_saved or invalid.
  final String status;
  final List<SyncProblem> problems;
}

/// What a sync does, so the rules can be tested without a phone or server.
abstract class SyncSteps {
  Future<List<LocalRecord>> records();
  Future<void> refreshReference();
  Future<List<SyncResult>> sendMembers(List<Map<String, Object?>> members);

  /// True when the photo was saved on the server.
  Future<bool> uploadPhoto(String id, String photo);
  Future<void> setState(String id, RecordState state, [List<SyncProblem> problems]);
  Future<void> markSent(LocalRecord record, String name);
}

/// Run one sync. SignedOutError is passed on: the caller asks the person to
/// sign in again (or removes the phone's data).
Future<SyncSummary> runSync(SyncSteps steps) async {
  final summary = SyncSummary();
  try {
    await steps.refreshReference();
    final records = await steps.records();
    final photoQueue = records.where((record) => record.state == RecordState.photoWaiting).toList();
    final ready = records.where((record) => record.state == RecordState.ready).toList();

    for (var start = 0; start < ready.length; start += batchSize) {
      final group = ready.sublist(start, start + batchSize > ready.length ? ready.length : start + batchSize);
      final results = await steps.sendMembers([
        for (final record in group) {...tidy(record.values).toJson(), 'id': record.id},
      ]);
      for (final (position, record) in group.indexed) {
        final result = results.where((item) => item.id == record.id).firstOrNull ??
            (position < results.length ? results[position] : null);
        if (result == null) continue; // no answer for it: it stays ready for the next sync
        if (result.status == 'invalid') {
          await steps.setState(record.id, RecordState.needsFixing, result.problems);
          summary.needsFixing++;
        } else if (record.photo != null) {
          await steps.setState(record.id, RecordState.photoWaiting);
          photoQueue.add(record.copyWith(state: RecordState.photoWaiting));
        } else {
          await steps.markSent(record, displayName(record.values));
          summary.sent++;
        }
      }
    }

    for (final (position, record) in photoQueue.indexed) {
      try {
        if (record.photo != null && !await steps.uploadPhoto(record.id, record.photo!)) {
          summary.photosWaiting++;
          continue;
        }
      } on OfflineError catch (error) {
        summary.photosWaiting += photoQueue.length - position;
        summary.stoppedBecause = error.message;
        break;
      }
      await steps.markSent(record, displayName(record.values));
      summary.sent++;
    }
  } on SignedOutError {
    rethrow;
  } on OfflineError catch (error) {
    summary.stoppedBecause = error.message;
  } on ServerError catch (error) {
    summary.stoppedBecause = error.message;
  } catch (_) {
    summary.stoppedBecause = 'Something went wrong while syncing. What was sent is kept; try again.';
  }
  return summary;
}

/// The real steps: the phone's database and the LHMIS server.
class ServerSync implements SyncSteps {
  ServerSync(this._api, this._auth, this._store);

  final Api _api;
  final Auth _auth;
  final Store _store;

  @override
  Future<List<LocalRecord>> records() => _store.records();

  @override
  Future<void> refreshReference() async {
    await downloadReference(_api, _auth, _store);
  }

  @override
  Future<List<SyncResult>> sendMembers(List<Map<String, Object?>> members) async {
    final response = await _api.post('/sync/members', {'members': members}, token: await _auth.accessToken());
    if (!response.ok) throw ServerError(response.message('The server could not take the records.'), response.status);
    return [for (final item in response.json['results'] as List) SyncResult.fromJson(item as Map<String, dynamic>)];
  }

  @override
  Future<bool> uploadPhoto(String id, String photo) async {
    final file = File(photo);
    if (!file.existsSync()) return true; // nothing left to send
    final response = await _api.upload('/sync/members/$id/photo', file, token: await _auth.accessToken());
    return response.ok;
  }

  @override
  Future<void> setState(String id, RecordState state, [List<SyncProblem> problems = const []]) =>
      _store.setState(id, state, problems);

  @override
  Future<void> markSent(LocalRecord record, String name) => _store.markSent(record, name);
}

/// Download the pick-lists (titles, age groups, neighbourhoods…) so the form works offline.
Future<Reference> downloadReference(Api api, Auth auth, Store store) async {
  final token = await auth.accessToken();
  final responses = await Future.wait([api.get('/codesets/', token: token), api.get('/neighbourhoods/', token: token)]);
  for (final response in responses) {
    if (!response.ok) throw ServerError(response.message('The pick-lists could not be downloaded.'), response.status);
  }
  final codes = [for (final code in responses[0].body as List) code as Map<String, dynamic>]
    ..sort((a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int));
  final byType = <String, List<PickOption>>{};
  for (final code in codes) {
    if (code['is_active'] != true) continue;
    byType.putIfAbsent(code['type'] as String, () => []).add(PickOption(code['code'] as String, code['display'] as String));
  }
  final places = [
    for (final place in responses[1].body as List)
      PickOption((place as Map<String, dynamic>)['id'] as String, place['name'] as String),
  ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  final reference = Reference(codesets: byType, neighbourhoods: places, updatedAt: DateTime.now());
  await store.storeReference(reference);
  return reference;
}
