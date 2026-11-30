/** What the screens share: who is signed in, the records on the phone, and the pick-lists. */
import { createContext, type ReactNode, useCallback, useContext, useEffect, useMemo, useState } from 'react'

import type { User } from '@/api/client'

import { hasSession, savedUser, signOut } from './auth'
import { EMPTY_REFERENCE, type LocalRecord, type Reference } from './member'
import { listRecords, listSent, loadReference, type SentEntry, wipeAll } from './records'

interface AppState {
  loaded: boolean
  /** The person signed in on this phone. Kept while they work offline, even if their session must be renewed. */
  user: User | null
  /** False when the session has ended: capturing still works, syncing needs signing in again. */
  sessionActive: boolean
  records: LocalRecord[]
  sent: SentEntry[]
  reference: Reference
  reload(): Promise<void>
  signedIn(user: User): void
  sessionEnded(): void
  /** Sign out. With `wipe`, everything on the phone is removed too. */
  leave(options?: { wipe?: boolean }): Promise<void>
}

const AppStateContext = createContext<AppState | null>(null)

export function AppStateProvider({ children }: { children: ReactNode }) {
  const [loaded, setLoaded] = useState(false)
  const [user, setUser] = useState<User | null>(null)
  const [sessionActive, setSessionActive] = useState(false)
  const [records, setRecords] = useState<LocalRecord[]>([])
  const [sent, setSent] = useState<SentEntry[]>([])
  const [reference, setReference] = useState<Reference>(EMPTY_REFERENCE)

  const reload = useCallback(async () => {
    const [nextRecords, nextSent, nextReference] = await Promise.all([listRecords(), listSent(), loadReference()])
    setRecords(nextRecords)
    setSent(nextSent)
    setReference(nextReference)
  }, [])

  useEffect(() => {
    void (async () => {
      const [person, active] = await Promise.all([savedUser(), hasSession()])
      setUser(person)
      setSessionActive(active)
      await reload()
      setLoaded(true)
    })()
  }, [reload])

  const value = useMemo<AppState>(
    () => ({
      loaded,
      user,
      sessionActive,
      records,
      sent,
      reference,
      reload,
      signedIn: (person) => {
        setUser(person)
        setSessionActive(true)
      },
      sessionEnded: () => setSessionActive(false),
      leave: async (options) => {
        await signOut()
        if (options?.wipe) await wipeAll()
        setUser(null)
        setSessionActive(false)
        await reload()
      },
    }),
    [loaded, user, sessionActive, records, sent, reference, reload],
  )

  return <AppStateContext.Provider value={value}>{children}</AppStateContext.Provider>
}

export function useAppState(): AppState {
  const state = useContext(AppStateContext)
  if (!state) throw new Error('useAppState must be used inside AppStateProvider')
  return state
}
