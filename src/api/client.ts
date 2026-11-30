import createClient from 'openapi-fetch'

import { API_URL } from '@/lib/config'

import type { components, paths } from './schema'

export type Schemas = components['schemas']
export type User = Schemas['UserResponse']
export type MemberValues = Schemas['MemberCreate']
export type SyncResult = Schemas['SyncResult']
export type SyncProblem = Schemas['SyncProblem']

/** No connection, or the server could not be reached. */
export class OfflineError extends Error {
  constructor() {
    super('No connection to the LHMIS server. Try again when you are online.')
  }
}

/** The server answered with an error. */
export class ServerError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message)
  }
}

/** The client for the LHMIS API. Requests that need a signed-in person get their token from `authorised`. */
export const api = createClient<paths>({ baseUrl: API_URL })

/** Run a request, turning a failed connection into OfflineError. */
export async function reach<T>(request: () => Promise<T>): Promise<T> {
  try {
    return await request()
  } catch (error) {
    if (error instanceof TypeError) throw new OfflineError() // fetch could not connect
    throw error
  }
}

/** The message the server gave for an error, or a fallback. */
export function serverMessage(body: unknown, fallback: string): string {
  const detail = (body as { detail?: unknown } | undefined)?.detail
  if (typeof detail === 'string') return detail
  if (Array.isArray(detail) && typeof detail[0]?.msg === 'string') return detail[0].msg
  return fallback
}
