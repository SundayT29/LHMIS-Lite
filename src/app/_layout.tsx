import { SplashScreen, Stack } from 'expo-router'
import { StatusBar } from 'expo-status-bar'
import { useEffect } from 'react'
import { SafeAreaProvider } from 'react-native-safe-area-context'

import { LockGate } from '@/components/LockGate'
import { AppStateProvider, useAppState } from '@/lib/app-state'
import { colors } from '@/lib/theme'

void SplashScreen.preventAutoHideAsync()

function Screens() {
  const { loaded } = useAppState()
  useEffect(() => {
    if (loaded) void SplashScreen.hideAsync()
  }, [loaded])
  if (!loaded) return null

  return (
    <Stack
      screenOptions={{
        headerStyle: { backgroundColor: colors.brand600 },
        headerTintColor: colors.white,
        headerTitleStyle: { fontWeight: '700' },
        contentStyle: { backgroundColor: colors.stone50 },
      }}
    >
      <Stack.Screen name="index" options={{ title: 'LHMIS' }} />
      <Stack.Screen name="sign-in" options={{ title: 'Sign in' }} />
      <Stack.Screen name="member/[id]" options={{ title: 'Newcomer' }} />
      <Stack.Screen name="settings" options={{ title: 'Settings' }} />
    </Stack>
  )
}

export default function RootLayout() {
  return (
    <SafeAreaProvider>
      <AppStateProvider>
        <StatusBar style="light" />
        <LockGate>
          <Screens />
        </LockGate>
      </AppStateProvider>
    </SafeAreaProvider>
  )
}
