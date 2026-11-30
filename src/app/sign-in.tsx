import { router, Stack } from 'expo-router'
import { useState } from 'react'
import { Alert, Image, KeyboardAvoidingView, ScrollView, StyleSheet, Text, View } from 'react-native'

import { Banner, Button, TextField } from '@/components/ui'
import { OfflineError, type User } from '@/api/client'
import { useAppState } from '@/lib/app-state'
import { signIn, signOut } from '@/lib/auth'
import { deleteRecordsOfOthers, recordsOfOthers } from '@/lib/records'
import { refreshReference } from '@/lib/reference'
import { colors, space } from '@/lib/theme'

/** Ask before removing records another person left waiting on this phone. */
function confirmTakeOver(count: number, owner: string | null): Promise<boolean> {
  return new Promise((resolve) => {
    Alert.alert(
      'Records from another person',
      `${count} record(s) captured by ${owner ?? 'someone else'} are waiting on this phone and have not been sent. ` +
        'If you continue they will be deleted. To keep them, cancel and let that person sign in and sync first.',
      [
        { text: 'Cancel', style: 'cancel', onPress: () => resolve(false) },
        { text: 'Delete and continue', style: 'destructive', onPress: () => resolve(true) },
      ],
      { cancelable: false },
    )
  })
}

export default function SignIn() {
  const { user, signedIn, reload } = useAppState()
  const [email, setEmail] = useState(user?.email ?? '')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  const submit = async () => {
    if (!email.trim() || !password) {
      setError('Enter your email and password.')
      return
    }
    setBusy(true)
    setError(null)
    try {
      const person: User = await signIn(email, password)
      const others = await recordsOfOthers(person.email)
      if (others.count > 0) {
        if (!(await confirmTakeOver(others.count, others.owner))) {
          await signOut()
          return
        }
        await deleteRecordsOfOthers(person.email)
      }
      try {
        await refreshReference() // the pick-lists for working offline
      } catch {
        // Not fatal: they are fetched again at the next sync.
      }
      signedIn(person)
      await reload()
      if (router.canGoBack()) router.back()
      else router.replace('/')
    } catch (problem) {
      setError(
        problem instanceof OfflineError
          ? 'Signing in needs a connection. Connect to the internet and try again.'
          : problem instanceof Error
            ? problem.message
            : 'Could not sign in.',
      )
    } finally {
      setBusy(false)
    }
  }

  return (
    <KeyboardAvoidingView behavior="padding" style={{ flex: 1 }}>
      <Stack.Screen options={{ headerShown: Boolean(user), title: 'Sign in again' }} />
      <ScrollView contentContainerStyle={styles.page} keyboardShouldPersistTaps="handled">
        {!user && (
          <View style={styles.brand}>
            <Image source={require('../../assets/icon.png')} style={styles.logo} />
            <Text style={styles.title}>LHMIS</Text>
            <Text style={styles.subtitle}>Register newcomers, even without a connection.</Text>
          </View>
        )}
        {user && (
          <Banner tone="info">Your session ended. Sign in again to sync. The records on this phone are kept.</Banner>
        )}
        {error && <Banner tone="error">{error}</Banner>}
        <TextField
          label="Email"
          value={email}
          onChange={setEmail}
          keyboardType="email-address"
          autoCapitalize="none"
          autoCorrect={false}
          autoComplete="email"
          textContentType="username"
        />
        <TextField
          label="Password"
          value={password}
          onChange={setPassword}
          secureTextEntry
          autoCapitalize="none"
          autoComplete="current-password"
          textContentType="password"
          returnKeyType="go"
          onSubmitEditing={() => void submit()}
        />
        <Button title="Sign in" icon="log-in-outline" loading={busy} onPress={() => void submit()} />
        <Text style={styles.note}>
          Use your LHMIS website account. Signing in needs a connection; after that the app works offline. If your
          password was reset, choose a new one on the website first.
        </Text>
      </ScrollView>
    </KeyboardAvoidingView>
  )
}

const styles = StyleSheet.create({
  page: { padding: space(5), gap: space(4), paddingTop: space(10), flexGrow: 1 },
  brand: { alignItems: 'center', gap: space(2), marginBottom: space(4) },
  logo: { width: 88, height: 88, borderRadius: 20 },
  title: { fontSize: 28, fontWeight: '800', color: colors.brand700 },
  subtitle: { fontSize: 15, color: colors.stone600, textAlign: 'center' },
  note: { fontSize: 13, color: colors.stone500, lineHeight: 19 },
})
