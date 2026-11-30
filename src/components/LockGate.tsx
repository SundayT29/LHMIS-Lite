/**
 * Keeps the app locked behind the phone's own fingerprint, face or screen PIN:
 * when it opens, and when it comes back after a while in the background. The
 * screens stay mounted underneath, so a half-filled form is not lost.
 */
import * as LocalAuthentication from 'expo-local-authentication'
import { createContext, type ReactNode, useCallback, useContext, useEffect, useRef, useState } from 'react'
import { AppState, Image, StyleSheet, Text, View } from 'react-native'

import { colors, space } from '@/lib/theme'

import { Button } from './ui'

// Time away before the app locks again. Long enough for taking a photo with the camera.
const LOCK_AFTER_MS = 2 * 60 * 1000

const DeviceSecuredContext = createContext<boolean | null>(null)

/** Whether the phone has a screen lock the app can use (null while checking). */
export function useDeviceSecured(): boolean | null {
  return useContext(DeviceSecuredContext)
}

export function LockGate({ children }: { children: ReactNode }) {
  const [secured, setSecured] = useState<boolean | null>(null)
  const [locked, setLocked] = useState(true)
  const [message, setMessage] = useState<string | null>(null)
  const leftAt = useRef<number | null>(null)
  const prompting = useRef(false)

  const unlock = useCallback(async () => {
    if (prompting.current) return
    prompting.current = true
    setMessage(null)
    try {
      const result = await LocalAuthentication.authenticateAsync({ promptMessage: 'Unlock LHMIS' })
      if (result.success) setLocked(false)
      else if (result.error !== 'user_cancel' && result.error !== 'system_cancel') {
        setMessage('Could not unlock. Try again.')
      }
    } finally {
      prompting.current = false
    }
  }, [])

  useEffect(() => {
    void (async () => {
      const level = await LocalAuthentication.getEnrolledLevelAsync()
      const hasLock = level !== LocalAuthentication.SecurityLevel.NONE
      setSecured(hasLock)
      if (hasLock) await unlock()
      else setLocked(false) // nothing to unlock with; the home screen asks for a screen lock
    })()
  }, [unlock])

  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      if (state === 'background') leftAt.current = Date.now()
      if (state === 'active' && secured && leftAt.current && Date.now() - leftAt.current > LOCK_AFTER_MS) {
        setLocked(true)
        void unlock()
      }
      if (state === 'active') leftAt.current = null
    })
    return () => subscription.remove()
  }, [secured, unlock])

  return (
    <DeviceSecuredContext.Provider value={secured}>
      {children}
      {locked && (
        <View style={[StyleSheet.absoluteFill, styles.cover]} accessibilityViewIsModal>
          <Image source={require('../../assets/splash-icon.png')} style={styles.logo} accessibilityIgnoresInvertColors />
          <Text style={styles.title}>LHMIS is locked</Text>
          {message && <Text style={styles.message}>{message}</Text>}
          {secured !== null && (
            <View style={{ alignSelf: 'stretch' }}>
              <Button title="Unlock" icon="lock-open-outline" variant="secondary" onPress={() => void unlock()} />
            </View>
          )}
        </View>
      )}
    </DeviceSecuredContext.Provider>
  )
}

const styles = StyleSheet.create({
  cover: {
    backgroundColor: colors.brand600,
    alignItems: 'center',
    justifyContent: 'center',
    padding: space(8),
    gap: space(4),
  },
  logo: { width: 120, height: 120 },
  title: { color: colors.white, fontSize: 20, fontWeight: '700' },
  message: { color: colors.brand100, fontSize: 15 },
})
