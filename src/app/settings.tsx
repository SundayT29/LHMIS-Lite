import { router } from 'expo-router'
import { useState } from 'react'
import { Alert, ScrollView, StyleSheet, Text, View } from 'react-native'

import { useDeviceSecured } from '@/components/LockGate'
import { Banner, Button, Section } from '@/components/ui'
import { useAppState } from '@/lib/app-state'
import { API_URL, APP_VERSION } from '@/lib/config'
import { colors, space } from '@/lib/theme'

function Row({ label, value }: { label: string; value: string }) {
  return (
    <View style={styles.row}>
      <Text style={styles.label}>{label}</Text>
      <Text style={styles.value} selectable>
        {value}
      </Text>
    </View>
  )
}

export default function Settings() {
  const { user, records, reference, leave } = useAppState()
  const secured = useDeviceSecured()
  const [busy, setBusy] = useState(false)
  const unsent = records.length

  const signOut = () => {
    const warning = unsent
      ? `${unsent} record(s) on this phone have not been sent and will be deleted. Sync first to keep them.`
      : 'The pick-lists and the Sent list are removed from this phone.'
    Alert.alert('Sign out?', warning, [
      { text: 'Cancel', style: 'cancel' },
      {
        text: unsent ? 'Delete and sign out' : 'Sign out',
        style: 'destructive',
        onPress: async () => {
          setBusy(true)
          await leave({ wipe: true })
          router.dismissTo('/sign-in')
        },
      },
    ])
  }

  return (
    <ScrollView contentContainerStyle={styles.page}>
      <Section title="Signed in">
        <Row label="Name" value={user ? `${user.first_name} ${user.last_name}` : '—'} />
        <Row label="Email" value={user?.email ?? '—'} />
      </Section>

      <Section title="This phone">
        {secured === false ? (
          <Banner tone="warn" title="No screen lock">
            Add a PIN or fingerprint in the phone&apos;s settings. LHMIS then locks itself when you leave it.
          </Banner>
        ) : (
          <Row label="App lock" value="On: uses this phone's fingerprint, face or PIN" />
        )}
        <Row label="Records waiting" value={String(unsent)} />
        <Row
          label="Pick-lists updated"
          value={reference.updatedAt ? new Date(reference.updatedAt).toLocaleString() : 'Not yet: sync once'}
        />
      </Section>

      <Section title="About">
        <Row label="Server" value={API_URL} />
        <Row label="App version" value={APP_VERSION} />
      </Section>

      <Button title="Sign out" icon="log-out-outline" variant="danger" loading={busy} onPress={signOut} />
    </ScrollView>
  )
}

const styles = StyleSheet.create({
  page: { padding: space(4), gap: space(4) },
  row: { gap: 2 },
  label: { fontSize: 13, color: colors.stone500 },
  value: { fontSize: 16, color: colors.stone900 },
})
