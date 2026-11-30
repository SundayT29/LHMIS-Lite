/**
 * Sending the ready records to the server, only when the collector taps Sync.
 *
 * Drafts are never sent. Ready records go in batches; the server answers for
 * each one, so a record that needs fixing stays on the phone with the reason
 * while the others go through. A record is sent with the id made on the
 * phone, so sending it again after a lost reply does not create a second
 * person. Once a person is saved their photo follows; when that is done too,
 * the record leaves the phone and its name goes on the Sent list.
 */
import { File, UploadType } from 'expo-file-system'

import { api, type MemberValues, OfflineError, reach, ServerError, serverMessage, type SyncResult } from '@/api/client'

import { getAccessToken, SignedOutError } from './auth'
import { API_URL } from './config'
import { displayName, type LocalRecord, type RecordState, tidy } from './member'
import * as store from './records'
import { refreshReference } from './reference'

export const BATCH_SIZE = 25

export interface SyncSummary {
  sent: number
  needsFixing: number
  photosWaiting: number
  /** Set when the sync stopped part-way (no connection, server error); what was done is kept. */
  stoppedBecause: string | null
}

export interface SyncSteps {
  records(): Promise<LocalRecord[]>
  refreshReference(): Promise<void>
  sendMembers(members: (MemberValues & { id: string })[]): Promise<SyncResult[]>
  /** True when the photo was saved on the server. */
  uploadPhoto(id: string, photo: string): Promise<boolean>
  setState(id: string, state: RecordState, problems?: SyncResult['problems']): Promise<void>
  markSent(record: LocalRecord, name: string): Promise<void>
}

function batches<T>(items: T[], size: number): T[][] {
  const groups: T[][] = []
  for (let start = 0; start < items.length; start += size) groups.push(items.slice(start, start + size))
  return groups
}

/** Run one sync. SignedOutError is passed on: the caller asks the person to sign in (or wipes the phone). */
export async function runSync(steps: SyncSteps): Promise<SyncSummary> {
  const summary: SyncSummary = { sent: 0, needsFixing: 0, photosWaiting: 0, stoppedBecause: null }
  try {
    await steps.refreshReference()
    const records = await steps.records()
    const photoQueue = records.filter((record) => record.state === 'photo_waiting')

    for (const group of batches(records.filter((record) => record.state === 'ready'), BATCH_SIZE)) {
      const results = await steps.sendMembers(group.map((record) => ({ ...tidy(record.values), id: record.id })))
      for (const [position, record] of group.entries()) {
        const result = results.find((item) => item.id === record.id) ?? results[position]
        if (!result) continue // no answer for it: it stays ready for the next sync
        if (result.status === 'invalid') {
          await steps.setState(record.id, 'needs_fixing', result.problems ?? [])
          summary.needsFixing++
        } else if (record.photo) {
          await steps.setState(record.id, 'photo_waiting')
          photoQueue.push({ ...record, state: 'photo_waiting' })
        } else {
          await steps.markSent(record, displayName(record.values))
          summary.sent++
        }
      }
    }

    for (const [position, record] of photoQueue.entries()) {
      try {
        if (record.photo && !(await steps.uploadPhoto(record.id, record.photo))) {
          summary.photosWaiting++
          continue
        }
      } catch (error) {
        if (!(error instanceof OfflineError)) throw error
        summary.photosWaiting += photoQueue.length - position
        summary.stoppedBecause = error.message
        break
      }
      await steps.markSent(record, displayName(record.values))
      summary.sent++
    }
  } catch (error) {
    if (error instanceof SignedOutError) throw error
    summary.stoppedBecause =
      error instanceof OfflineError || error instanceof ServerError
        ? error.message
        : 'Something went wrong while syncing. What was sent is kept; try again.'
  }
  return summary
}

// -------------------------
// The real steps
// -------------------------

async function sendMembers(members: (MemberValues & { id: string })[]): Promise<SyncResult[]> {
  const token = await getAccessToken()
  const { data, error, response } = await reach(() =>
    api.POST('/api/v1/sync/members', {
      body: { members: members as unknown as Record<string, unknown>[] },
      headers: { Authorization: `Bearer ${token}` },
    }),
  )
  if (!data) throw new ServerError(serverMessage(error, 'The server could not take the records.'), response.status)
  return data.results
}

async function uploadPhoto(id: string, photo: string): Promise<boolean> {
  const file = new File(photo)
  if (!file.exists) return true // nothing left to send
  const token = await getAccessToken()
  try {
    const result = await file.upload(`${API_URL}/api/v1/sync/members/${id}/photo`, {
      httpMethod: 'POST',
      uploadType: UploadType.MULTIPART,
      fieldName: 'file',
      mimeType: 'image/jpeg',
      headers: { Authorization: `Bearer ${token}` },
    })
    return result.status === 200
  } catch {
    throw new OfflineError()
  }
}

let running: Promise<SyncSummary> | null = null

/** Sync now, once at a time. */
export function syncNow(): Promise<SyncSummary> {
  running ??= runSync({
    records: store.listRecords,
    refreshReference: async () => {
      await refreshReference()
    },
    sendMembers,
    uploadPhoto,
    setState: (id, state, problems) => store.setState(id, state, problems ?? []),
    markSent: store.markSent,
  }).finally(() => {
    running = null
  })
  return running
}
