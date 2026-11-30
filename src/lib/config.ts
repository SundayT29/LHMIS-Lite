import Constants from 'expo-constants'

/** The LHMIS server. Set EXPO_PUBLIC_API_URL while developing (for example the PC's address on the Wi-Fi). */
export const API_URL = (
  process.env.EXPO_PUBLIC_API_URL ??
  (Constants.expoConfig?.extra?.apiUrl as string | undefined) ??
  'https://lhmis.fastapicloud.dev'
).replace(/\/+$/, '')

export const APP_VERSION = Constants.expoConfig?.version ?? '1.0.0'
