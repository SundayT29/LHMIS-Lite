/// The people captured on this phone, the list of those sent, and the
/// pick-lists kept for working offline, in a database encrypted with
/// SQLCipher. Its key is made on first use and kept in the phone's protected
/// storage, so the file is unreadable if copied off the phone.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../models/member.dart';
import 'photos.dart';

class SentEntry {
  const SentEntry(this.id, this.name, this.sentAt);
  final String id;
  final String name;
  final DateTime sentAt;
}

class Store {
  Store([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _keyName = 'lhmis.database-key';
  // The Sent list is kept this long, so a collector can see what went through.
  static const _sentKept = Duration(days: 90);

  Future<Database>? _opening;

  Future<String> _databaseKey() async {
    var key = await _storage.read(key: _keyName);
    if (key == null) {
      final random = Random.secure();
      key = List.generate(32, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await _storage.write(key: _keyName, value: key);
    }
    return key;
  }

  Future<Database> _open() async => openDatabase(
    p.join(await getDatabasesPath(), 'lhmis.db'),
    password: await _databaseKey(),
    version: 1,
    onCreate: (db, version) async {
      await db.execute('''
        CREATE TABLE records (
          id TEXT PRIMARY KEY NOT NULL,
          state TEXT NOT NULL,
          owner TEXT NOT NULL,
          values_json TEXT NOT NULL,
          photo TEXT,
          problems_json TEXT NOT NULL DEFAULT '[]',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE sent (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL,
          owner TEXT NOT NULL,
          sent_at TEXT NOT NULL
        )''');
      await db.execute('CREATE TABLE reference (key TEXT PRIMARY KEY NOT NULL, json TEXT NOT NULL)');
    },
  );

  Future<Database> get _db => _opening ??= _open();

  LocalRecord _fromRow(Map<String, Object?> row) => LocalRecord(
    id: row['id'] as String,
    state: RecordState.fromCode(row['state'] as String),
    owner: row['owner'] as String,
    values: MemberValues.fromJson(jsonDecode(row['values_json'] as String) as Map<String, dynamic>),
    photo: row['photo'] as String?,
    problems: [
      for (final problem in jsonDecode(row['problems_json'] as String) as List)
        SyncProblem.fromJson(problem as Map<String, dynamic>),
    ],
    createdAt: DateTime.parse(row['created_at'] as String),
    updatedAt: DateTime.parse(row['updated_at'] as String),
  );

  Future<List<LocalRecord>> records() async {
    final rows = await (await _db).query('records', orderBy: 'updated_at DESC');
    return rows.map(_fromRow).toList();
  }

  Future<void> save(LocalRecord record) async {
    await (await _db).insert('records', {
      'id': record.id,
      'state': record.state.code,
      'owner': record.owner,
      'values_json': jsonEncode(record.values.toJson()),
      'photo': record.photo,
      'problems_json': jsonEncode([for (final problem in record.problems) problem.toJson()]),
      'created_at': record.createdAt.toUtc().toIso8601String(),
      'updated_at': record.updatedAt.toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setState(String id, RecordState state, [List<SyncProblem> problems = const []]) async {
    await (await _db).update(
      'records',
      {
        'state': state.code,
        'problems_json': jsonEncode([for (final problem in problems) problem.toJson()]),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Remove a record but not its photo file.
  Future<void> remove(String id) async {
    await (await _db).delete('records', where: 'id = ?', whereArgs: [id]);
  }

  /// Remove a record and its photo from the phone.
  Future<void> delete(LocalRecord record) async {
    await (await _db).delete('records', where: 'id = ?', whereArgs: [record.id]);
    if (record.photo != null) await deletePhoto(record.photo!);
  }

  /// A record is on the server with its photo: it leaves the phone, and its
  /// name goes on the Sent list.
  Future<void> markSent(LocalRecord record, String name) async {
    await (await _db).transaction((txn) async {
      await txn.delete('records', where: 'id = ?', whereArgs: [record.id]);
      await txn.insert('sent', {
        'id': record.id,
        'name': name,
        'owner': record.owner,
        'sent_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    if (record.photo != null) await deletePhoto(record.photo!);
  }

  Future<List<SentEntry>> sent() async {
    final db = await _db;
    final cutoff = DateTime.now().subtract(_sentKept).toUtc().toIso8601String();
    await db.delete('sent', where: 'sent_at < ?', whereArgs: [cutoff]);
    final rows = await db.query('sent', orderBy: 'sent_at DESC');
    return [
      for (final row in rows)
        SentEntry(row['id'] as String, row['name'] as String, DateTime.parse(row['sent_at'] as String).toLocal()),
    ];
  }

  /// How many waiting records belong to someone other than [email], and whose.
  Future<(int, String?)> recordsOfOthers(String email) async {
    final rows = await (await _db).rawQuery(
      'SELECT COUNT(*) AS count, MAX(owner) AS owner FROM records WHERE owner <> ?',
      [email],
    );
    return ((rows.first['count'] as int?) ?? 0, rows.first['owner'] as String?);
  }

  /// Remove the waiting records (and photos) of everyone but [email].
  Future<void> deleteRecordsOfOthers(String email) async {
    final db = await _db;
    final photos = await db.query('records', columns: ['photo'], where: 'owner <> ? AND photo IS NOT NULL', whereArgs: [email]);
    await db.transaction((txn) async {
      await txn.delete('records', where: 'owner <> ?', whereArgs: [email]);
      await txn.delete('sent', where: 'owner <> ?', whereArgs: [email]);
    });
    for (final row in photos) {
      await deletePhoto(row['photo'] as String);
    }
  }

  /// Remove every record, photo, the Sent list and the pick-lists.
  Future<void> wipeAll() async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('records');
      await txn.delete('sent');
      await txn.delete('reference');
    });
    await deleteAllPhotos();
  }

  /// Note which record a photo is being picked for. If the phone closes the app
  /// while the camera is open, the photo can be given to it at the next start.
  Future<void> setPhotoFor(String? recordId) async {
    final db = await _db;
    if (recordId == null) {
      await db.delete('reference', where: 'key = ?', whereArgs: ['photo-for']);
    } else {
      await db.insert('reference', {
        'key': 'photo-for',
        'json': jsonEncode(recordId),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<String?> photoFor() async {
    final rows = await (await _db).query('reference', where: 'key = ?', whereArgs: ['photo-for']);
    return rows.isEmpty ? null : jsonDecode(rows.first['json'] as String) as String;
  }

  Future<Reference> reference() async {
    final rows = await (await _db).query('reference', where: 'key = ?', whereArgs: ['pick-lists']);
    if (rows.isEmpty) return const Reference();
    return Reference.fromJson(jsonDecode(rows.first['json'] as String) as Map<String, dynamic>);
  }

  Future<void> storeReference(Reference reference) async {
    await (await _db).insert('reference', {
      'key': 'pick-lists',
      'json': jsonEncode(reference.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
