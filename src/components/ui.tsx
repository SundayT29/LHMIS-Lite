/** Building blocks for the screens, in the website's colours. */
import Ionicons from '@expo/vector-icons/Ionicons'
import { DateTimePickerAndroid } from '@react-native-community/datetimepicker'
import { type ComponentProps, type ReactNode, useMemo, useState } from 'react'
import {
  ActivityIndicator,
  FlatList,
  Modal,
  Platform,
  Pressable,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  type TextInputProps,
  View,
} from 'react-native'
import { SafeAreaView } from 'react-native-safe-area-context'

import type { PickOption } from '@/lib/member'
import { colors, radius, space } from '@/lib/theme'

export type IconName = ComponentProps<typeof Ionicons>['name']

// -------------------------
// Buttons
// -------------------------

type ButtonVariant = 'primary' | 'secondary' | 'ghost' | 'danger'

export function Button({
  title,
  onPress,
  variant = 'primary',
  icon,
  disabled,
  loading,
  accessibilityHint,
}: {
  title: string
  onPress: () => void
  variant?: ButtonVariant
  icon?: IconName
  disabled?: boolean
  loading?: boolean
  accessibilityHint?: string
}) {
  const look = buttonLooks[variant]
  const inactive = disabled || loading
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: inactive, busy: loading }}
      accessibilityHint={accessibilityHint}
      disabled={inactive}
      onPress={onPress}
      android_ripple={{ color: look.ripple }}
      style={({ pressed }) => [
        styles.button,
        { backgroundColor: look.background, borderColor: look.border },
        pressed && Platform.OS === 'ios' && { opacity: 0.7 },
        inactive && { opacity: 0.5 },
      ]}
    >
      {loading ? (
        <ActivityIndicator color={look.text} />
      ) : (
        icon && <Ionicons name={icon} size={20} color={look.text} />
      )}
      <Text style={[styles.buttonText, { color: look.text }]}>{title}</Text>
    </Pressable>
  )
}

const buttonLooks: Record<ButtonVariant, { background: string; border: string; text: string; ripple: string }> = {
  primary: { background: colors.brand600, border: colors.brand600, text: colors.white, ripple: colors.brand700 },
  secondary: { background: colors.white, border: colors.stone300, text: colors.stone900, ripple: colors.stone200 },
  ghost: { background: 'transparent', border: 'transparent', text: colors.brand600, ripple: colors.brand100 },
  danger: { background: colors.white, border: colors.red700, text: colors.red700, ripple: colors.red50 },
}

// -------------------------
// Layout
// -------------------------

export function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <View style={styles.section}>
      <Text style={styles.sectionTitle} accessibilityRole="header">
        {title}
      </Text>
      <View style={{ gap: space(4) }}>{children}</View>
    </View>
  )
}

type Tone = 'info' | 'warn' | 'error' | 'success'
const tones: Record<Tone, { background: string; text: string; icon: IconName }> = {
  info: { background: colors.blue50, text: colors.blue700, icon: 'information-circle-outline' },
  warn: { background: colors.amber50, text: colors.amber700, icon: 'warning-outline' },
  error: { background: colors.red50, text: colors.red700, icon: 'alert-circle-outline' },
  success: { background: colors.green50, text: colors.green700, icon: 'checkmark-circle-outline' },
}

export function Banner({ tone, title, children }: { tone: Tone; title?: string; children?: ReactNode }) {
  const look = tones[tone]
  return (
    <View style={[styles.banner, { backgroundColor: look.background }]} accessibilityRole="alert">
      <Ionicons name={look.icon} size={20} color={look.text} />
      <View style={{ flex: 1, gap: 2 }}>
        {title && <Text style={[styles.bannerTitle, { color: look.text }]}>{title}</Text>}
        {typeof children === 'string' ? (
          <Text style={{ color: look.text, fontSize: 14 }}>{children}</Text>
        ) : (
          children
        )}
      </View>
    </View>
  )
}

// -------------------------
// Fields
// -------------------------

function FieldFrame({
  label,
  required,
  error,
  hint,
  children,
}: {
  label: string
  required?: boolean
  error?: string
  hint?: string
  children: ReactNode
}) {
  return (
    <View style={{ gap: space(1.5) }}>
      <Text style={styles.label}>
        {label}
        {required && <Text style={{ color: colors.brand600 }}> *</Text>}
      </Text>
      {children}
      {error ? (
        <Text style={styles.error}>{error}</Text>
      ) : hint ? (
        <Text style={styles.hint}>{hint}</Text>
      ) : null}
    </View>
  )
}

export function TextField({
  label,
  value,
  onChange,
  required,
  error,
  hint,
  ...input
}: {
  label: string
  value: string | null | undefined
  onChange: (value: string) => void
  required?: boolean
  error?: string
  hint?: string
} & Omit<TextInputProps, 'value' | 'onChangeText' | 'onChange'>) {
  return (
    <FieldFrame label={label} required={required} error={error} hint={hint}>
      <TextInput
        accessibilityLabel={label}
        value={value ?? ''}
        onChangeText={onChange}
        placeholderTextColor={colors.stone400}
        style={[styles.input, input.multiline && styles.multiline, error && styles.inputError]}
        {...input}
      />
    </FieldFrame>
  )
}

/** A pick-list that opens as a full-screen list, with a search box for long lists. */
export function SelectField({
  label,
  value,
  options,
  onChange,
  required,
  error,
  emptyLabel = 'Choose…',
  clearLabel,
}: {
  label: string
  value: string | null | undefined
  options: PickOption[]
  onChange: (value: string | null) => void
  required?: boolean
  error?: string
  emptyLabel?: string
  /** When set, the list offers this to clear the choice. */
  clearLabel?: string
}) {
  const [open, setOpen] = useState(false)
  const [search, setSearch] = useState('')
  const chosen = options.find((option) => option.value === value)
  const shown = useMemo(() => {
    const words = search.trim().toLowerCase()
    return words ? options.filter((option) => option.label.toLowerCase().includes(words)) : options
  }, [options, search])

  const choose = (next: string | null) => {
    onChange(next)
    setOpen(false)
    setSearch('')
  }

  return (
    <FieldFrame label={label} required={required} error={error}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`${label}: ${chosen?.label ?? 'not chosen'}`}
        onPress={() => setOpen(true)}
        style={[styles.input, styles.select, error && styles.inputError]}
      >
        <Text style={{ flex: 1, fontSize: 16, color: chosen ? colors.stone900 : colors.stone400 }} numberOfLines={1}>
          {chosen?.label ?? (value ? value : emptyLabel)}
        </Text>
        <Ionicons name="chevron-down" size={18} color={colors.stone500} />
      </Pressable>
      <Modal visible={open} animationType="slide" onRequestClose={() => setOpen(false)}>
        <SafeAreaView style={{ flex: 1, backgroundColor: colors.white }}>
          <View style={styles.modalHeader}>
            <Text style={styles.modalTitle}>{label}</Text>
            <Button title="Close" variant="ghost" onPress={() => setOpen(false)} />
          </View>
          {options.length > 10 && (
            <View style={{ paddingHorizontal: space(4), paddingBottom: space(2) }}>
              <TextInput
                accessibilityLabel={`Search ${label.toLowerCase()}`}
                placeholder="Search…"
                placeholderTextColor={colors.stone400}
                value={search}
                onChangeText={setSearch}
                style={styles.input}
                autoCorrect={false}
              />
            </View>
          )}
          <FlatList
            data={shown}
            keyExtractor={(option) => option.value}
            keyboardShouldPersistTaps="handled"
            ListHeaderComponent={
              clearLabel && value ? <OptionRow label={clearLabel} muted onPress={() => choose(null)} /> : undefined
            }
            ListEmptyComponent={
              <Text style={[styles.hint, { padding: space(4) }]}>
                {options.length ? 'Nothing matches.' : 'No choices yet. Sync once to download the pick-lists.'}
              </Text>
            }
            renderItem={({ item }) => (
              <OptionRow label={item.label} selected={item.value === value} onPress={() => choose(item.value)} />
            )}
          />
        </SafeAreaView>
      </Modal>
    </FieldFrame>
  )
}

function OptionRow({
  label,
  selected,
  muted,
  onPress,
}: {
  label: string
  selected?: boolean
  muted?: boolean
  onPress: () => void
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ selected }}
      onPress={onPress}
      android_ripple={{ color: colors.stone200 }}
      style={styles.option}
    >
      <Text style={{ flex: 1, fontSize: 16, color: muted ? colors.stone500 : colors.stone900 }}>{label}</Text>
      {selected && <Ionicons name="checkmark" size={20} color={colors.brand600} />}
    </Pressable>
  )
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** "2026-11-30" as "30 Nov 2026". */
export function formatDate(iso: string): string {
  const [year, month, day] = iso.split('-').map(Number)
  return `${day} ${MONTHS[month - 1]} ${year}`
}

function toIso(date: Date): string {
  const pad = (value: number) => String(value).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

export function DateField({
  label,
  value,
  onChange,
  required,
  error,
  hint,
}: {
  label: string
  value: string | null | undefined
  onChange: (value: string | null) => void
  required?: boolean
  error?: string
  hint?: string
}) {
  const open = () => {
    const [year, month, day] = (value ?? toIso(new Date())).split('-').map(Number)
    DateTimePickerAndroid.open({
      value: new Date(year, month - 1, day),
      mode: 'date',
      maximumDate: new Date(),
      onChange: (event, date) => {
        if (event.type === 'set' && date) onChange(toIso(date))
      },
    })
  }
  return (
    <FieldFrame label={label} required={required} error={error} hint={hint}>
      <View style={{ flexDirection: 'row', gap: space(2) }}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={`${label}: ${value ? formatDate(value) : 'not set'}`}
          onPress={open}
          style={[styles.input, styles.select, { flex: 1 }, error && styles.inputError]}
        >
          <Text style={{ flex: 1, fontSize: 16, color: value ? colors.stone900 : colors.stone400 }}>
            {value ? formatDate(value) : 'Choose a date'}
          </Text>
          <Ionicons name="calendar-outline" size={18} color={colors.stone500} />
        </Pressable>
        {value && !required && (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={`Clear ${label.toLowerCase()}`}
            onPress={() => onChange(null)}
            style={[styles.input, { justifyContent: 'center' }]}
          >
            <Ionicons name="close" size={18} color={colors.stone500} />
          </Pressable>
        )}
      </View>
    </FieldFrame>
  )
}

export function ToggleField({
  label,
  value,
  onChange,
}: {
  label: string
  value: boolean
  onChange: (value: boolean) => void
}) {
  return (
    <Pressable
      accessibilityRole="switch"
      accessibilityState={{ checked: value }}
      onPress={() => onChange(!value)}
      style={styles.toggle}
    >
      <Text style={[styles.label, { flex: 1 }]}>{label}</Text>
      <Switch
        value={value}
        onValueChange={onChange}
        trackColor={{ true: colors.brand500, false: colors.stone300 }}
        thumbColor={colors.white}
        accessibilityLabel={label}
      />
    </Pressable>
  )
}

// -------------------------
// Status
// -------------------------

export function Badge({ label, tone }: { label: string; tone: Tone | 'neutral' }) {
  const look =
    tone === 'neutral' ? { background: colors.stone100, text: colors.stone600 } : tones[tone]
  return (
    <View style={[styles.badge, { backgroundColor: look.background }]}>
      <Text style={{ color: look.text, fontSize: 12, fontWeight: '600' }}>{label}</Text>
    </View>
  )
}

const styles = StyleSheet.create({
  button: {
    minHeight: 48,
    paddingHorizontal: space(4),
    borderRadius: radius,
    borderWidth: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: space(2),
    overflow: 'hidden',
  },
  buttonText: { fontSize: 16, fontWeight: '600' },
  section: {
    backgroundColor: colors.white,
    borderRadius: radius + 2,
    padding: space(4),
    gap: space(4),
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: colors.stone200,
  },
  sectionTitle: { fontSize: 13, fontWeight: '700', color: colors.brand700, textTransform: 'uppercase', letterSpacing: 0.6 },
  banner: { flexDirection: 'row', gap: space(2.5), padding: space(3), borderRadius: radius, alignItems: 'flex-start' },
  bannerTitle: { fontSize: 14, fontWeight: '700' },
  label: { fontSize: 14, fontWeight: '600', color: colors.stone700 },
  hint: { fontSize: 13, color: colors.stone500 },
  error: { fontSize: 13, color: colors.red700, fontWeight: '500' },
  input: {
    minHeight: 48,
    borderWidth: 1,
    borderColor: colors.stone300,
    borderRadius: radius,
    paddingHorizontal: space(3),
    fontSize: 16,
    color: colors.stone900,
    backgroundColor: colors.white,
  },
  multiline: { minHeight: 96, paddingTop: space(3), textAlignVertical: 'top' },
  inputError: { borderColor: colors.red700 },
  select: { flexDirection: 'row', alignItems: 'center', gap: space(2) },
  modalHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingLeft: space(4),
    paddingRight: space(1),
    paddingVertical: space(2),
  },
  modalTitle: { fontSize: 18, fontWeight: '700', color: colors.stone900 },
  option: {
    minHeight: 52,
    paddingHorizontal: space(4),
    flexDirection: 'row',
    alignItems: 'center',
    borderBottomWidth: StyleSheet.hairlineWidth,
    borderBottomColor: colors.stone200,
  },
  toggle: { flexDirection: 'row', alignItems: 'center', minHeight: 48 },
  badge: { paddingHorizontal: space(2), paddingVertical: 2, borderRadius: 999, alignSelf: 'flex-start' },
})
