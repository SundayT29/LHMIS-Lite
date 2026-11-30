/** Download the pick-lists (titles, age groups, neighbourhoods…) so the form works offline. */
import { api, reach, ServerError, serverMessage } from '@/api/client'

import { getAccessToken } from './auth'
import type { PickOption, Reference } from './member'
import { storeReference } from './records'

export async function refreshReference(): Promise<Reference> {
  const token = await getAccessToken()
  const headers = { Authorization: `Bearer ${token}` }
  const [codesets, neighbourhoods] = await reach(() =>
    Promise.all([api.GET('/api/v1/codesets/', { headers }), api.GET('/api/v1/neighbourhoods/', { headers })]),
  )
  if (!codesets.data || !neighbourhoods.data) {
    const failed = codesets.data ? neighbourhoods : codesets
    throw new ServerError(serverMessage(failed.error, 'The pick-lists could not be downloaded.'), failed.response.status)
  }

  const byType: Record<string, PickOption[]> = {}
  for (const code of [...codesets.data].sort((a, b) => a.sort_order - b.sort_order)) {
    if (!code.is_active) continue
    ;(byType[code.type] ??= []).push({ value: code.code, label: code.display })
  }
  const reference: Reference = {
    codesets: byType,
    neighbourhoods: neighbourhoods.data
      .map((place) => ({ value: place.id, label: place.name }))
      .sort((a, b) => a.label.localeCompare(b.label)),
    updatedAt: new Date().toISOString(),
  }
  await storeReference(reference)
  return reference
}
