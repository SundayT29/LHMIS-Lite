import Ionicons from '@expo/vector-icons/Ionicons'
import * as Crypto from 'expo-crypto'
import { router, Stack, useLocalSearchParams, usePreventRemove } from 'expo-router'
import { useMemo, useRef, useState } from 'react'
import {
  Alert,
  Image,
  KeyboardAvoidingView,
  ScrollView,
  type ScrollViewInstance,
  StyleSheet,
  Text,
  View,
} from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'

import type { MemberValues } from '@/api/client'
import {
  Banner,
  Button,
  DateField,
  Section,
  SelectField,
  TextField,
  ToggleField,
} from '@/components/ui'
import { useAppState } from '@/lib/app-state'
import {
  CODE_FIELDS,
  describeProblem,
  displayName,
  emptyMember,
  type LocalRecord,
  problemsForReady,
  REQUIRED,
  tidy,
} from '@/lib/member'
import { CameraPermissionError, deletePhoto, takePhoto } from '@/lib/photos'
import { deleteRecord, saveRecord } from '@/lib/records'
import { colors, space } from '@/lib/theme'

export default function MemberForm() {
  const { id } = useLocalSearchParams<{ id: string }>()
  const { user, records, reference, reload } = useAppState()
  const existing = useMemo(() => records.find((record) => record.id === id), [records, id])
  const isNew = id === 'new' || !existing

  const [values, setValues] = useState<MemberValues>(() => existing?.values ?? emptyMember())
  const [photo, setPhoto] = useState<string | null>(existing?.photo ?? null)
  const [errors, setErrors] = useState<Record<string, string>>({})
  const [changed, setChanged] = useState(false)
  const [saving, setSaving] = useState(false)
  // Photos taken in this visit and not yet saved, removed if the changes are discarded.
  const newPhotos = useRef<string[]>([])
  const scroll = useRef<ScrollViewInstance>(null)
  const insets = useSafeAreaInsets()

  const allowLeave = usePreventRemove(changed && !saving, ({ repeat }) => {
    Alert.alert('Discard changes?', 'What you entered since the last save will be lost.', [
      { text: 'Keep editing', style: 'cancel' },
      {
        text: 'Discard',
        style: 'destructive',
        onPress: () => {
          newPhotos.current.forEach(deletePhoto)
          setChanged(false)
          repeat()
        },
      },
    ])
  })

  const set = <K extends keyof MemberValues>(key: K, value: MemberValues[K]) => {
    setValues((current) => ({ ...current, [key]: value }))
    setChanged(true)
    if (errors[key as string]) setErrors(({ [key as string]: _, ...rest }) => rest)
  }
  const text = (key: keyof MemberValues) => ({
    value: (values[key] as string | null) ?? '',
    onChange: (value: string) => set(key, value as never),
    error: errors[key as string],
    required: REQUIRED.includes(key),
  })
  const code = (key: keyof MemberValues, emptyLabel?: string) => ({
    value: values[key] as string | null,
    options: reference.codesets[CODE_FIELDS[key] ?? ''] ?? [],
    onChange: (value: string | null) => set(key, value as never),
    error: errors[key as string],
    required: REQUIRED.includes(key),
    clearLabel: REQUIRED.includes(key) ? undefined : (emptyLabel ?? 'Not recorded'),
  })

  const addPhoto = async () => {
    try {
      const taken = await takePhoto()
      if (!taken) return
      newPhotos.current.push(taken)
      setPhoto(taken)
      setChanged(true)
    } catch (error) {
      Alert.alert(
        'Photo',
        error instanceof CameraPermissionError ? error.message : 'The photo could not be taken. Try again.',
      )
    }
  }

  const save = async (state: 'draft' | 'ready') => {
    if (!user) return
    if (state === 'ready') {
      const problems = problemsForReady(values, reference)
      setErrors(problems)
      if (Object.keys(problems).length) {
        scroll.current?.scrollTo({ y: 0, animated: true })
        return
      }
    }
    setSaving(true)
    const now = new Date().toISOString()
    const record: LocalRecord = {
      id: existing?.id ?? Crypto.randomUUID(),
      state,
      owner: user.email,
      values: tidy(values),
      photo,
      problems: [],
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    }
    try {
      await saveRecord(record)
      // A photo replaced in this visit is no longer needed.
      if (existing?.photo && existing.photo !== photo) deletePhoto(existing.photo)
      newPhotos.current.filter((taken) => taken !== photo).forEach(deletePhoto)
      newPhotos.current = []
      setChanged(false)
      allowLeave()
      await reload()
    } catch {
      setSaving(false)
      Alert.alert('Not saved', 'The record could not be saved on the phone. Try again.')
      return
    }

    if (state === 'ready' && isNew) {
      Alert.alert('Saved', `${displayName(record.values)} is ready to send. Tap Sync when you are online.`, [
        {
          text: 'Add another',
          // A fresh form each time (the extra value makes it a new screen).
          onPress: () => router.replace({ pathname: '/member/[id]', params: { id: 'new', n: Date.now() } }),
        },
        { text: 'Done', style: 'cancel', onPress: () => router.back() },
      ])
    } else {
      router.back()
    }
  }

  const remove = () => {
    if (!existing) return
    Alert.alert('Delete this record?', `${displayName(existing.values)} will be removed from this phone.`, [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Delete',
        style: 'destructive',
        onPress: async () => {
          setSaving(true)
          allowLeave()
          newPhotos.current.forEach(deletePhoto)
          await deleteRecord(existing)
          await reload()
          router.back()
        },
      },
    ])
  }

  const errorCount = Object.keys(errors).length

  return (
    <KeyboardAvoidingView behavior="padding" style={{ flex: 1 }}>
      <Stack.Screen options={{ title: existing ? displayName(existing.values) : 'New person' }} />
      <ScrollView
        ref={scroll}
        contentContainerStyle={styles.page}
        keyboardShouldPersistTaps="handled"
      >
        {existing?.state === 'needs_fixing' && existing.problems.length > 0 && (
          <Banner tone="error" title="The website could not accept this record">
            <View style={{ gap: 2 }}>
              {existing.problems.map((problem, index) => (
                <Text key={index} style={{ color: colors.red700, fontSize: 14 }}>
                  • {describeProblem(problem)}
                </Text>
              ))}
            </View>
          </Banner>
        )}
        {errorCount > 0 && (
          <Banner tone="error" title="Not ready yet">
            {`Fix the ${errorCount} highlighted field${errorCount === 1 ? '' : 's'}, or save as a draft to finish later.`}
          </Banner>
        )}

        <View style={styles.photoRow}>
          {photo ? (
            <Image source={{ uri: photo }} style={styles.photo} accessibilityLabel="Photo" />
          ) : (
            <View style={[styles.photo, styles.noPhoto]}>
              <Ionicons name="person" size={40} color={colors.stone400} />
            </View>
          )}
          <View style={{ flex: 1, gap: space(2) }}>
            <Button
              title={photo ? 'Retake photo' : 'Take photo'}
              icon="camera-outline"
              variant="secondary"
              onPress={() => void addPhoto()}
            />
            {photo && (
              <Button
                title="Remove photo"
                variant="ghost"
                onPress={() => {
                  setPhoto(null)
                  setChanged(true)
                }}
              />
            )}
          </View>
        </View>

        <Section title="Personal">
          <SelectField label="Title" {...code('title')} />
          <SelectField label="Gender" {...code('gender')} />
          <TextField label="First name" autoCapitalize="words" {...text('first_name')} />
          <TextField label="Surname" autoCapitalize="words" {...text('surname')} />
          <TextField label="Other name" autoCapitalize="words" {...text('other_name')} />
          <SelectField label="Marital status" {...code('relationship_status')} />
          <SelectField label="Age group" {...code('age_group')} />
          <DateField
            label="Date of birth"
            value={values.dob}
            onChange={(value) => set('dob', value)}
            error={errors.dob}
            hint="Pick the real year if you know it. Birthdays are shown as day and month."
          />
          <SelectField label="Nationality" {...code('nationality')} />
          <TextField label="Profession" placeholder="Occupation" {...text('profession')} />
        </Section>

        <Section title="Contact">
          <TextField label="Phone number" keyboardType="phone-pad" placeholder="080…" {...text('phone_number')} />
          <TextField label="Second phone number" keyboardType="phone-pad" {...text('phone_number_2')} />
          <TextField
            label="Email"
            keyboardType="email-address"
            autoCapitalize="none"
            autoCorrect={false}
            {...text('email')}
          />
          <SelectField
            label="Neighbourhood"
            value={values.neighbourhood_id}
            options={reference.neighbourhoods}
            onChange={(value) => set('neighbourhood_id', value)}
            error={errors.neighbourhood_id}
            emptyLabel="Not attached"
            clearLabel="Not attached"
          />
          <TextField label="Address" multiline {...text('address')} />
        </Section>

        <Section title="Church life">
          <DateField
            label="First visit date"
            value={values.visit_date}
            onChange={(value) => set('visit_date', value)}
            error={errors.visit_date}
            required
          />
          <TextField label="Invited by" autoCapitalize="words" placeholder="Name of the person" {...text('invited_by')} />
          <TextField label="Present location" placeholder="For members away from home" {...text('present_location')} />
          <ToggleField label="Born again" value={values.born_again ?? false} onChange={(on) => set('born_again', on)} />
          {values.born_again && (
            <TextField
              label="Year born again"
              keyboardType="number-pad"
              maxLength={4}
              value={values.born_again_year == null ? '' : String(values.born_again_year)}
              onChange={(value) => set('born_again_year', value ? Number(value.replace(/\D/g, '')) || null : null)}
              error={errors.born_again_year}
            />
          )}
          <ToggleField
            label="Spirit filled"
            value={values.spirit_filled ?? false}
            onChange={(on) => set('spirit_filled', on)}
          />
          <TextField label="Remarks" multiline {...text('remarks')} />
        </Section>

        {!isNew && (
          <Button title="Delete this record" icon="trash-outline" variant="danger" onPress={remove} />
        )}
      </ScrollView>

      <View style={[styles.actions, { paddingBottom: space(3) + insets.bottom }]}>
        <View style={{ flex: 1 }}>
          <Button
            title="Save as draft"
            variant="secondary"
            disabled={saving}
            accessibilityHint="Keeps it on the phone. Drafts are never sent."
            onPress={() => void save('draft')}
          />
        </View>
        <View style={{ flex: 1 }}>
          <Button
            title="Save"
            icon="checkmark"
            loading={saving}
            accessibilityHint="Checks the record and marks it ready to send at the next sync."
            onPress={() => void save('ready')}
          />
        </View>
      </View>
    </KeyboardAvoidingView>
  )
}

const styles = StyleSheet.create({
  page: { padding: space(4), gap: space(4), paddingBottom: space(8) },
  photoRow: { flexDirection: 'row', alignItems: 'center', gap: space(4) },
  photo: { width: 96, height: 96, borderRadius: 48, backgroundColor: colors.stone100 },
  noPhoto: { alignItems: 'center', justifyContent: 'center' },
  actions: {
    flexDirection: 'row',
    gap: space(3),
    paddingHorizontal: space(4),
    paddingTop: space(3),
    backgroundColor: colors.white,
    borderTopWidth: StyleSheet.hairlineWidth,
    borderTopColor: colors.stone200,
  },
})
