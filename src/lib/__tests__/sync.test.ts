import { OfflineError, type SyncResult } from '@/api/client'

import { SignedOutError } from '../auth'
import { emptyMember, type LocalRecord, type RecordState } from '../member'
import { BATCH_SIZE, runSync, type SyncSteps } from '../sync'

jest.mock('../records', () => ({}))
jest.mock('../reference', () => ({ refreshReference: jest.fn() }))
jest.mock('expo-secure-store', () => ({}))
jest.mock('expo-file-system', () => ({ File: jest.fn(), UploadType: { MULTIPART: 1 } }))

let counter = 0
function record(state: RecordState, extra: Partial<LocalRecord> = {}): LocalRecord {
  counter += 1
  return {
    id: `id-${counter}`,
    state,
    owner: 'collector@example.com',
    values: { ...emptyMember(), first_name: 'Person', surname: String(counter) },
    photo: null,
    problems: [],
    createdAt: '2026-11-30T10:00:00Z',
    updatedAt: '2026-11-30T10:00:00Z',
    ...extra,
  }
}

function fakeSteps(records: LocalRecord[], answer?: (id: string) => SyncResult): SyncSteps & {
  sentBatches: string[][]
  states: Record<string, RecordState>
  sentNames: string[]
} {
  const fake = {
    sentBatches: [] as string[][],
    states: {} as Record<string, RecordState>,
    sentNames: [] as string[],
    records: async () => records,
    refreshReference: jest.fn(async () => undefined),
    sendMembers: jest.fn(async (members: { id: string }[]) => {
      fake.sentBatches.push(members.map((member) => member.id))
      return members.map((member) => answer?.(member.id) ?? { id: member.id, status: 'saved' as const, problems: [] })
    }),
    uploadPhoto: jest.fn(async () => true),
    setState: jest.fn(async (id: string, state: RecordState) => {
      fake.states[id] = state
    }),
    markSent: jest.fn(async (item: LocalRecord, name: string) => {
      fake.sentNames.push(name)
    }),
  }
  return fake
}

it('sends only ready records, never drafts', async () => {
  const ready = record('ready')
  const draft = record('draft')
  const steps = fakeSteps([ready, draft])
  const summary = await runSync(steps)
  expect(steps.sentBatches).toEqual([[ready.id]])
  expect(steps.markSent).toHaveBeenCalledTimes(1)
  expect(summary).toEqual({ sent: 1, needsFixing: 0, photosWaiting: 0, stoppedBecause: null })
})

it('sends in batches', async () => {
  const many = Array.from({ length: BATCH_SIZE + 3 }, () => record('ready'))
  const steps = fakeSteps(many)
  await runSync(steps)
  expect(steps.sentBatches.map((batch) => batch.length)).toEqual([BATCH_SIZE, 3])
})

it('keeps a refused record on the phone as needing fixing, and sends the rest', async () => {
  const good = record('ready')
  const bad = record('ready')
  const steps = fakeSteps([good, bad], (id) =>
    id === bad.id
      ? { id, status: 'invalid', problems: [{ field: 'title', message: "'X' is not an available title" }] }
      : { id, status: 'saved', problems: [] },
  )
  const summary = await runSync(steps)
  expect(steps.states[bad.id]).toBe('needs_fixing')
  expect(steps.setState).toHaveBeenCalledWith(bad.id, 'needs_fixing', [
    { field: 'title', message: "'X' is not an available title" },
  ])
  expect(summary.sent).toBe(1)
  expect(summary.needsFixing).toBe(1)
})

it('treats a record the server already has as sent (a retry after a lost reply)', async () => {
  const steps = fakeSteps([record('ready')], (id) => ({ id, status: 'already_saved', problems: [] }))
  expect((await runSync(steps)).sent).toBe(1)
})

it('sends the photo after the person is saved, then removes the record', async () => {
  const withPhoto = record('ready', { photo: 'file:///photos/a.jpg' })
  const steps = fakeSteps([withPhoto])
  const summary = await runSync(steps)
  expect(steps.states[withPhoto.id]).toBe('photo_waiting')
  expect(steps.uploadPhoto).toHaveBeenCalledWith(withPhoto.id, 'file:///photos/a.jpg')
  expect(steps.markSent).toHaveBeenCalledTimes(1)
  expect(summary.sent).toBe(1)
})

it('keeps the record while its photo is still to send', async () => {
  const withPhoto = record('ready', { photo: 'file:///photos/a.jpg' })
  const steps = fakeSteps([withPhoto])
  steps.uploadPhoto = jest.fn(async () => false)
  const summary = await runSync(steps)
  expect(steps.markSent).not.toHaveBeenCalled()
  expect(summary.photosWaiting).toBe(1)
})

it('retries photos left from an earlier sync without sending the person again', async () => {
  const waiting = record('photo_waiting', { photo: 'file:///photos/b.jpg' })
  const steps = fakeSteps([waiting])
  await runSync(steps)
  expect(steps.sendMembers).not.toHaveBeenCalled()
  expect(steps.uploadPhoto).toHaveBeenCalledWith(waiting.id, 'file:///photos/b.jpg')
  expect(steps.markSent).toHaveBeenCalledTimes(1)
})

it('stops when the connection drops, keeping what was done', async () => {
  const first = record('ready', { photo: 'file:///photos/1.jpg' })
  const second = record('ready', { photo: 'file:///photos/2.jpg' })
  const steps = fakeSteps([first, second])
  steps.uploadPhoto = jest.fn(async () => {
    throw new OfflineError()
  })
  const summary = await runSync(steps)
  expect(summary.photosWaiting).toBe(2)
  expect(summary.stoppedBecause).toContain('No connection')
  expect(steps.states[first.id]).toBe('photo_waiting')
})

it('reports no connection before sending anything', async () => {
  const steps = fakeSteps([record('ready')])
  steps.refreshReference = jest.fn(async () => {
    throw new OfflineError()
  })
  const summary = await runSync(steps)
  expect(steps.sendMembers).not.toHaveBeenCalled()
  expect(summary.stoppedBecause).toContain('No connection')
})

it('passes on a session that has ended, so the app can ask to sign in', async () => {
  const steps = fakeSteps([record('ready')])
  steps.refreshReference = jest.fn(async () => {
    throw new SignedOutError('Your session has ended.', 'ended')
  })
  await expect(runSync(steps)).rejects.toBeInstanceOf(SignedOutError)
})
