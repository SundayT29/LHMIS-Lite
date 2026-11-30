import { describeProblem, displayName, emptyMember, problemsForReady, type Reference, tidy } from '../member'

const TODAY = new Date(2026, 10, 30) // 30 Nov 2026

const reference: Reference = {
  codesets: {
    TITLE: [{ value: 'MR', label: 'Mr' }, { value: 'SIS', label: 'Sis' }],
    GENDER: [{ value: 'MALE', label: 'Male' }, { value: 'FEMALE', label: 'Female' }],
    MARITAL_STATUS: [{ value: 'SINGLE', label: 'Single' }],
    AGE_GROUP: [{ value: 'ADULT', label: 'Adult' }],
    NATIONALITY: [{ value: 'NIGERIA', label: 'Nigeria' }],
  },
  neighbourhoods: [{ value: 'n-1', label: 'Barrack Road' }],
  updatedAt: null,
}

function complete() {
  return {
    ...emptyMember(TODAY),
    title: 'SIS',
    gender: 'FEMALE' as const,
    first_name: 'Ada',
    surname: 'Obi',
    relationship_status: 'SINGLE' as const,
    age_group: 'ADULT',
  }
}

describe('a new person', () => {
  it('starts with today as the first visit and Nigeria as nationality', () => {
    const person = emptyMember(TODAY)
    expect(person.visit_date).toBe('2026-11-30')
    expect(person.nationality).toBe('NIGERIA')
    expect(person.born_again).toBe(false)
  })

  it('is shown by name, or as unnamed', () => {
    expect(displayName({ first_name: ' Ada ', other_name: null, surname: 'Obi' })).toBe('Ada Obi')
    expect(displayName({ first_name: '', other_name: null, surname: '' })).toBe('Unnamed person')
  })
})

describe('marking a record ready', () => {
  it('accepts a complete record', () => {
    expect(problemsForReady(complete(), reference, TODAY)).toEqual({})
  })

  it('needs the same fields as the website', () => {
    const problems = problemsForReady(emptyMember(TODAY), reference, TODAY)
    expect(Object.keys(problems).sort()).toEqual(
      ['age_group', 'first_name', 'gender', 'relationship_status', 'surname', 'title'].sort(),
    )
    expect(problems.first_name).toBe('First name is required')
  })

  it('treats blank names as missing', () => {
    expect(problemsForReady({ ...complete(), surname: '   ' }, reference, TODAY).surname).toBeDefined()
  })

  it('checks email, phone, dates and the born-again year', () => {
    const problems = problemsForReady(
      {
        ...complete(),
        email: 'ada@',
        phone_number: 'call me',
        visit_date: '2026-12-01',
        dob: '2027-01-01',
        born_again: true,
        born_again_year: 1850,
      },
      reference,
      TODAY,
    )
    expect(Object.keys(problems).sort()).toEqual(['born_again_year', 'dob', 'email', 'phone_number', 'visit_date'])
  })

  it('accepts usual Nigerian phone numbers', () => {
    for (const phone of ['08031234567', '+234 803 123 4567', '0803-123-4567']) {
      expect(problemsForReady({ ...complete(), phone_number: phone }, reference, TODAY)).toEqual({})
    }
  })

  it('refuses a pick-list value that has been withdrawn since the draft was made', () => {
    const problems = problemsForReady({ ...complete(), title: 'PASTOR', neighbourhood_id: 'gone' }, reference, TODAY)
    expect(problems.title).toContain('no longer available')
    expect(problems.neighbourhood_id).toContain('no longer available')
  })
})

describe('tidying before saving', () => {
  it('trims text, drops blanks and lower-cases the email', () => {
    const tidied = tidy({ ...complete(), first_name: ' Ada ', other_name: '  ', email: ' Ada@Example.COM ' })
    expect(tidied.first_name).toBe('Ada')
    expect(tidied.other_name).toBeNull()
    expect(tidied.email).toBe('ada@example.com')
  })

  it('drops the born-again year when not born again, and never sends a photo link', () => {
    const tidied = tidy({ ...complete(), born_again: false, born_again_year: 2001, profile_picture_link: 'x.jpg' })
    expect(tidied.born_again_year).toBeNull()
    expect(tidied.profile_picture_link).toBeNull()
  })
})

it('describes server problems with the field label', () => {
  expect(describeProblem({ field: 'surname', message: 'String should have at least 1 character' })).toBe(
    'Surname: String should have at least 1 character',
  )
  expect(describeProblem({ field: null, message: "'X' is not an available title" })).toBe(
    "'X' is not an available title",
  )
})
