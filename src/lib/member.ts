/** A person being registered on the phone, and the rules a record must meet before it can be sent. */
import type { MemberValues, SyncProblem } from '@/api/client'

/** draft: being filled in, never sent. ready: complete, sent on the next sync.
 * needs_fixing: the server refused it. photo_waiting: saved on the server, its photo still to send. */
export type RecordState = 'draft' | 'ready' | 'needs_fixing' | 'photo_waiting'

export interface LocalRecord {
  id: string
  state: RecordState
  owner: string
  values: MemberValues
  /** The photo file on the phone, already made small. */
  photo: string | null
  problems: SyncProblem[]
  createdAt: string
  updatedAt: string
}

export interface PickOption {
  value: string
  label: string
}

/** Pick-lists kept on the phone for working offline. */
export interface Reference {
  codesets: Record<string, PickOption[]>
  neighbourhoods: PickOption[]
  updatedAt: string | null
}

export const EMPTY_REFERENCE: Reference = { codesets: {}, neighbourhoods: [], updatedAt: null }

export const LABELS: Record<string, string> = {
  title: 'Title',
  gender: 'Gender',
  first_name: 'First name',
  surname: 'Surname',
  other_name: 'Other name',
  relationship_status: 'Marital status',
  age_group: 'Age group',
  dob: 'Date of birth',
  nationality: 'Nationality',
  profession: 'Profession',
  phone_number: 'Phone number',
  phone_number_2: 'Second phone number',
  email: 'Email',
  neighbourhood_id: 'Neighbourhood',
  address: 'Address',
  visit_date: 'First visit date',
  invited_by: 'Invited by',
  present_location: 'Present location',
  born_again: 'Born again',
  born_again_year: 'Year born again',
  spirit_filled: 'Spirit filled',
  remarks: 'Remarks',
}

/** Fields a new registration must have, as on the website. */
export const REQUIRED: (keyof MemberValues)[] = [
  'title',
  'gender',
  'first_name',
  'surname',
  'relationship_status',
  'age_group',
  'visit_date',
]

/** Which pick-list each coded field draws from. */
export const CODE_FIELDS: Partial<Record<keyof MemberValues, string>> = {
  title: 'TITLE',
  gender: 'GENDER',
  relationship_status: 'MARITAL_STATUS',
  age_group: 'AGE_GROUP',
  nationality: 'NATIONALITY',
}

/** A date as YYYY-MM-DD in the phone's time zone. */
export function isoDate(date: Date): string {
  const pad = (value: number) => String(value).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

export function emptyMember(today: Date = new Date()): MemberValues {
  return {
    title: null,
    first_name: '',
    surname: '',
    other_name: null,
    gender: null,
    relationship_status: null,
    age_group: null,
    nationality: 'NIGERIA',
    dob: null,
    profession: null,
    phone_number: null,
    phone_number_2: null,
    email: null,
    address: null,
    neighbourhood_id: null,
    visit_date: isoDate(today),
    invited_by: null,
    invited_by_member_id: null,
    present_location: null,
    born_again: false,
    born_again_year: null,
    spirit_filled: false,
    remarks: null,
    profile_picture_link: null,
  }
}

export function displayName(values: Pick<MemberValues, 'first_name' | 'surname' | 'other_name'>): string {
  const name = [values.first_name, values.other_name, values.surname]
    .map((part) => part?.trim())
    .filter(Boolean)
    .join(' ')
  return name || 'Unnamed person'
}

const EMAIL = /^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$/
const PHONE = /^\+?[\d\s()-]{7,20}$/

/** Tidy the values before saving or sending: trimmed text, blanks as nothing. */
export function tidy(values: MemberValues): MemberValues {
  const result = { ...values } as Record<string, unknown>
  for (const [key, value] of Object.entries(result)) {
    if (typeof value === 'string') {
      const trimmed = value.trim()
      result[key] = trimmed === '' && key !== 'first_name' && key !== 'surname' ? null : trimmed
    }
  }
  const tidied = result as MemberValues
  if (tidied.email) tidied.email = tidied.email.toLowerCase()
  if (!tidied.born_again) tidied.born_again_year = null
  tidied.profile_picture_link = null // the photo is sent on its own
  return tidied
}

/**
 * What stops a record being marked ready, by field. Empty when it may be sent.
 * The server checks again with the same rules.
 */
export function problemsForReady(
  values: MemberValues,
  reference: Reference,
  today: Date = new Date(),
): Record<string, string> {
  const problems: Record<string, string> = {}
  const tidied = tidy(values)
  for (const field of REQUIRED) {
    const value = tidied[field]
    if (value === null || value === undefined || value === '') problems[field] = `${LABELS[field]} is required`
  }
  if (tidied.email && !EMAIL.test(tidied.email)) problems.email = 'Enter a valid email address'
  for (const field of ['phone_number', 'phone_number_2'] as const) {
    const phone = tidied[field]
    if (phone && !PHONE.test(phone)) problems[field] = 'Enter a valid phone number'
  }
  const todayIso = isoDate(today)
  for (const field of ['visit_date', 'dob'] as const) {
    const value = tidied[field]
    if (value && value > todayIso) problems[field] = `${LABELS[field]} cannot be in the future`
  }
  if (tidied.born_again && tidied.born_again_year != null) {
    const year = tidied.born_again_year
    if (!Number.isInteger(year) || year < 1900 || year > today.getFullYear()) {
      problems.born_again_year = `Enter a year between 1900 and ${today.getFullYear()}`
    }
  }
  // A pick-list value must still be on offer (it may have been withdrawn since a draft was made).
  for (const [field, type] of Object.entries(CODE_FIELDS)) {
    const code = tidied[field as keyof MemberValues]
    const options = reference.codesets[type]
    if (code && options && !options.some((option) => option.value === code)) {
      problems[field] = `${LABELS[field]} '${code}' is no longer available; choose another`
    }
  }
  if (tidied.neighbourhood_id && !reference.neighbourhoods.some((place) => place.value === tidied.neighbourhood_id)) {
    problems.neighbourhood_id = 'This neighbourhood is no longer available; choose another'
  }
  return problems
}

/** A server problem in words a collector understands. */
export function describeProblem(problem: SyncProblem): string {
  const field = problem.field?.split('.').pop()
  const label = field ? LABELS[field] : undefined
  return label ? `${label}: ${problem.message}` : problem.message
}
