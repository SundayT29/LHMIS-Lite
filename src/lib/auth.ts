/**
 * Signing in on the app.
 *
 * Signing in needs a connection. The server returns a short-lived access token
 * (kept in memory) and a renewal token, kept in the phone's protected storage,
 * which gets a new access token when one is needed to sync. The app is used
 * offline between syncs; only syncing needs a live session.
 */
import * as SecureStore from 'expo-secure-store'

import { api, reach, ServerError, serverMessage, type User } from '@/api/client'

const RENEWAL_KEY = 'lhmis.renewal'
const USER_KEY = 'lhmis.user'
// Renew a little before the access token runs out.
const EARLY_MS = 60_000

/** Why the server ended the session. "deactivated" and "not_allowed" mean the phone's data is removed. */
export type EndReason = 'ended' | 'expired' | 'deactivated' | 'not_allowed'

export class SignedOutError extends Error {
  constructor(
    message: string,
    readonly reason: EndReason,
  ) {
    super(message)
  }
}

let access: { token: string; expiresAt: number } | null = null
let renewing: Promise<string> | null = null

/** The person last signed in on this phone, if any (kept while their session needs renewing). */
export async function savedUser(): Promise<User | null> {
  const value = await SecureStore.getItemAsync(USER_KEY)
  return value ? (JSON.parse(value) as User) : null
}

/** Whether the phone holds a session that may still be renewed. */
export async function hasSession(): Promise<boolean> {
  return (await SecureStore.getItemAsync(RENEWAL_KEY)) !== null
}

export async function signIn(email: string, password: string): Promise<User> {
  const { data, error, response } = await reach(() =>
    api.POST('/api/v1/auth/app/login', { body: { email: email.trim().toLowerCase(), password } }),
  )
  if (!data) {
    throw new ServerError(serverMessage(error, 'Could not sign in. Please try again.'), response.status)
  }
  await SecureStore.setItemAsync(RENEWAL_KEY, data.refresh_token)
  await SecureStore.setItemAsync(USER_KEY, JSON.stringify(data.user))
  access = { token: data.access_token, expiresAt: Date.now() + data.expires_in * 1000 }
  return data.user
}

async function renew(): Promise<string> {
  const renewal = await SecureStore.getItemAsync(RENEWAL_KEY)
  if (!renewal) throw new SignedOutError('Sign in again to sync.', 'ended')
  const { data, error, response } = await reach(() =>
    api.POST('/api/v1/auth/app/refresh', { body: { refresh_token: renewal } }),
  )
  if (response.status === 401) {
    await SecureStore.deleteItemAsync(RENEWAL_KEY)
    access = null
    const ended = error as { detail?: string; reason?: EndReason } | undefined
    throw new SignedOutError(ended?.detail ?? 'Sign in again to sync.', ended?.reason ?? 'ended')
  }
  if (!data) throw new ServerError(serverMessage(error, 'The server could not be reached.'), response.status)
  access = { token: data.access_token, expiresAt: Date.now() + data.expires_in * 1000 }
  return data.access_token
}

/** A valid access token, renewed if needed. Throws SignedOutError or OfflineError. */
export async function getAccessToken(): Promise<string> {
  if (access && access.expiresAt - EARLY_MS > Date.now()) return access.token
  renewing ??= renew().finally(() => {
    renewing = null
  })
  return renewing
}

/** Sign out on this phone (and on the server, if it can be reached). */
export async function signOut(): Promise<void> {
  const renewal = await SecureStore.getItemAsync(RENEWAL_KEY)
  if (renewal) {
    try {
      await api.POST('/api/v1/auth/app/logout', { body: { refresh_token: renewal } })
    } catch {
      // Offline: the session still ends on the phone, and on the server when it runs out.
    }
  }
  await SecureStore.deleteItemAsync(RENEWAL_KEY)
  await SecureStore.deleteItemAsync(USER_KEY)
  access = null
}
