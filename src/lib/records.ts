/** The people captured on this phone, the list of those sent, and the pick-lists kept for working offline. */
import type { MemberValues, SyncProblem } from '@/api/client'

import { database } from './db'
import { type LocalRecord, type RecordState, type Reference, EMPTY_REFERENCE } from './member'
import { deletePhoto, deleteAllPhotos } from './photos'

interface RecordRow {
  id: string
  state: RecordState
  owner: string
  values_json: string
  photo: string | null
  problems_json: string
  created_at: string
  updated_at: string
}

export interface SentEntry {
  id: string
  name: string
  sentAt: string
}

// The Sent list is kept this long, so a collector can see what went through.
const SENT_KEPT_DAYS = 30

function fromRow(row: RecordRow): LocalRecord {
  return {
    id: row.id,
    state: row.state,
    owner: row.owner,
    values: JSON.parse(row.values_json) as MemberValues,
    photo: row.photo,
    problems: JSON.parse(row.problems_json) as SyncProblem[],
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  }
}

export async function listRecords(): Promise<LocalRecord[]> {
  const db = await database()
  const rows = await db.getAllAsync<RecordRow>('SELECT * FROM records ORDER BY updated_at DESC')
  return rows.map(fromRow)
}

export async function getRecord(id: string): Promise<LocalRecord | null> {
  const db = await database()
  const row = await db.getFirstAsync<RecordRow>('SELECT * FROM records WHERE id = ?', id)
  return row ? fromRow(row) : null
}

export async function saveRecord(record: LocalRecord): Promise<void> {
  const db = await database()
  await db.runAsync(
    `INSERT INTO records (id, state, owner, values_json, photo, problems_json, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT (id) DO UPDATE SET state = excluded.state, owner = excluded.owner,
       values_json = excluded.values_json, photo = excluded.photo, problems_json = excluded.problems_json,
       updated_at = excluded.updated_at`,
    record.id,
    record.state,
    record.owner,
    JSON.stringify(record.values),
    record.photo,
    JSON.stringify(record.problems),
    record.createdAt,
    record.updatedAt,
  )
}

export async function setState(id: string, state: RecordState, problems: SyncProblem[] = []): Promise<void> {
  const db = await database()
  await db.runAsync(
    'UPDATE records SET state = ?, problems_json = ?, updated_at = ? WHERE id = ?',
    state,
    JSON.stringify(problems),
    new Date().toISOString(),
    id,
  )
}

/** Remove a record and its photo from the phone. */
export async function deleteRecord(record: LocalRecord): Promise<void> {
  const db = await database()
  await db.runAsync('DELETE FROM records WHERE id = ?', record.id)
  if (record.photo) deletePhoto(record.photo)
}

/** A record is on the server with its photo: it leaves the phone, and its name goes on the Sent list. */
export async function markSent(record: LocalRecord, name: string): Promise<void> {
  const db = await database()
  await db.withTransactionAsync(async () => {
    await db.runAsync('DELETE FROM records WHERE id = ?', record.id)
    await db.runAsync(
      'INSERT OR REPLACE INTO sent (id, name, owner, sent_at) VALUES (?, ?, ?, ?)',
      record.id,
      name,
      record.owner,
      new Date().toISOString(),
    )
  })
  if (record.photo) deletePhoto(record.photo)
}

export async function listSent(): Promise<SentEntry[]> {
  const db = await database()
  const cutoff = new Date(Date.now() - SENT_KEPT_DAYS * 24 * 3600 * 1000).toISOString()
  await db.runAsync('DELETE FROM sent WHERE sent_at < ?', cutoff)
  const rows = await db.getAllAsync<{ id: string; name: string; sent_at: string }>(
    'SELECT id, name, sent_at FROM sent ORDER BY sent_at DESC',
  )
  return rows.map((row) => ({ id: row.id, name: row.name, sentAt: row.sent_at }))
}

/** How many waiting records belong to someone other than `email`. */
export async function recordsOfOthers(email: string): Promise<{ count: number; owner: string | null }> {
  const db = await database()
  const row = await db.getFirstAsync<{ count: number; owner: string | null }>(
    'SELECT COUNT(*) AS count, MAX(owner) AS owner FROM records WHERE owner <> ?',
    email,
  )
  return { count: row?.count ?? 0, owner: row?.owner ?? null }
}

/** Remove the waiting records (and photos) of everyone but `email`, e.g. when someone else signs in. */
export async function deleteRecordsOfOthers(email: string): Promise<void> {
  const db = await database()
  const photos = await db.getAllAsync<{ photo: string }>(
    'SELECT photo FROM records WHERE owner <> ? AND photo IS NOT NULL',
    email,
  )
  await db.withTransactionAsync(async () => {
    await db.runAsync('DELETE FROM records WHERE owner <> ?', email)
    await db.runAsync('DELETE FROM sent WHERE owner <> ?', email)
  })
  for (const { photo } of photos) deletePhoto(photo)
}

/** Remove every record, photo and the Sent list from the phone. */
export async function wipeAll(): Promise<void> {
  const db = await database()
  await db.execAsync('DELETE FROM records; DELETE FROM sent; DELETE FROM reference;')
  deleteAllPhotos()
}

export async function loadReference(): Promise<Reference> {
  const db = await database()
  const row = await db.getFirstAsync<{ json: string }>("SELECT json FROM reference WHERE key = 'pick-lists'")
  return row ? (JSON.parse(row.json) as Reference) : EMPTY_REFERENCE
}

export async function storeReference(reference: Reference): Promise<void> {
  const db = await database()
  await db.runAsync(
    "INSERT OR REPLACE INTO reference (key, json) VALUES ('pick-lists', ?)",
    JSON.stringify(reference),
  )
}
