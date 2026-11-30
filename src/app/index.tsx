import Ionicons from '@expo/vector-icons/Ionicons'
import { useNetworkState } from 'expo-network'
import { Redirect, router, Stack } from 'expo-router'
import { useMemo, useState } from 'react'
import { Alert, FlatList, Image, Pressable, StyleSheet, Text, View } from 'react-native'

import { Badge, Banner, Button } from '@/components/ui'
import { useDeviceSecured } from '@/components/LockGate'
import { useAppState } from '@/lib/app-state'
import { SignedOutError } from '@/lib/auth'
import { describeProblem, displayName, type LocalRecord, type RecordState } from '@/lib/member'
import { syncNow, type SyncSummary } from '@/lib/sync'
import { colors, radius, space } from '@/lib/theme'

const STATE_BADGES: Record<RecordState, { label: string; tone: 'neutral' | 'info' | 'error' | 'warn' }> = {
  needs_fixing: { label: 'Needs fixing', tone: 'error' },
  ready: { label: 'Ready', tone: 'info' },
  draft: { label: 'Draft', tone: 'neutral' },
  photo_waiting: { label: 'Photo to send', tone: 'warn' },
}
const ORDER: RecordState[] = ['needs_fixing', 'ready', 'draft', 'photo_waiting']

function when(iso: string): string {
  const date = new Date(iso)
  const today = new Date().toDateString() === date.toDateString()
  const time = date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
  return today ? `today ${time}` : `${date.toLocaleDateString([], { day: 'numeric', month: 'short' })} ${time}`
}

function summaryText(summary: SyncSummary): string {
  const lines: string[] = []
  lines.push(summary.sent ? `${summary.sent} sent to the website.` : 'Nothing new was sent.')
  if (summary.needsFixing) lines.push(`${summary.needsFixing} need fixing: open them to see why.`)
  if (summary.photosWaiting) lines.push(`${summary.photosWaiting} photo(s) still to send: sync again later.`)
  if (summary.stoppedBecause) lines.push(`Stopped: ${summary.stoppedBecause}`)
  return lines.join('\n')
}

export default function Home() {
  const { user, sessionActive, records, sent, reference, reload, sessionEnded, leave } = useAppState()
  const network = useNetworkState()
  const secured = useDeviceSecured()
  const [tab, setTab] = useState<'waiting' | 'sent'>('waiting')
  const [syncing, setSyncing] = useState(false)

  const waiting = useMemo(
    () => [...records].sort((a, b) => ORDER.indexOf(a.state) - ORDER.indexOf(b.state)),
    [records],
  )
  const toSend = records.filter((record) => record.state === 'ready' || record.state === 'photo_waiting').length
  const drafts = records.filter((record) => record.state === 'draft').length
  const online = network.isConnected !== false && network.isInternetReachable !== false

  if (!user) return <Redirect href="/sign-in" />

  const sync = async () => {
    if (!sessionActive) {
      router.push('/sign-in')
      return
    }
    setSyncing(true)
    try {
      const summary = await syncNow()
      await reload()
      Alert.alert(summary.stoppedBecause ? 'Sync stopped' : 'Sync finished', summaryText(summary))
    } catch (error) {
      if (!(error instanceof SignedOutError)) throw error
      if (error.reason === 'deactivated' || error.reason === 'not_allowed') {
        await leave({ wipe: true })
        Alert.alert('Signed out', `${error.message} The records on this phone have been removed.`)
      } else {
        sessionEnded()
        Alert.alert('Sign in again', `${error.message} The records on this phone are kept.`, [
          { text: 'Later', style: 'cancel' },
          { text: 'Sign in', onPress: () => router.push('/sign-in') },
        ])
      }
    } finally {
      setSyncing(false)
    }
  }

  const open = (record: LocalRecord) => {
    if (record.state === 'photo_waiting') {
      Alert.alert(
        displayName(record.values),
        'This person is already on the website. Only their photo is still to send; tap Sync when you are online.',
      )
      return
    }
    router.push({ pathname: '/member/[id]', params: { id: record.id } })
  }

  return (
    <View style={{ flex: 1 }}>
      <Stack.Screen
        options={{
          headerRight: () => (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="Settings"
              hitSlop={12}
              onPress={() => router.push('/settings')}
            >
              <Ionicons name="settings-outline" size={22} color={colors.white} />
            </Pressable>
          ),
        }}
      />
      <FlatList
        data={tab === 'waiting' ? waiting : []}
        keyExtractor={(record) => record.id}
        contentContainerStyle={{ padding: space(4), gap: space(3), paddingBottom: space(10) }}
        ListHeaderComponent={
          <View style={{ gap: space(3) }}>
            {secured === false && (
              <Banner tone="warn" title="Set a screen lock">
                This phone has no screen lock, so anyone holding it can open LHMIS. Add a PIN or fingerprint in the
                phone&apos;s settings.
              </Banner>
            )}
            {!sessionActive && (
              <Banner tone="info" title="Sign in again to sync">
                You can keep registering people. Sign in when you are online to send them.
              </Banner>
            )}

            <View style={styles.card}>
              <View style={styles.statusRow}>
                <View style={[styles.dot, { backgroundColor: online ? colors.green700 : colors.stone400 }]} />
                <Text style={styles.statusText}>
                  {online ? 'Online' : 'Offline'}
                  {reference.updatedAt ? ` · last synced ${when(reference.updatedAt)}` : ' · not synced yet'}
                </Text>
              </View>
              <Text style={styles.counts}>
                {toSend} ready to send · {drafts} draft{drafts === 1 ? '' : 's'}
              </Text>
              <Button
                title={toSend ? `Sync ${toSend} ready` : 'Sync'}
                icon="cloud-upload-outline"
                variant="secondary"
                loading={syncing}
                disabled={!online}
                accessibilityHint="Sends the ready records to the website. Drafts stay on the phone."
                onPress={() => void sync()}
              />
              {!online && <Text style={styles.muted}>Connect to the internet to sync.</Text>}
            </View>

            <Button
              title="Add newcomer"
              icon="person-add-outline"
              onPress={() => router.push({ pathname: '/member/[id]', params: { id: 'new' } })}
            />

            <View style={styles.tabs} accessibilityRole="tablist">
              {(['waiting', 'sent'] as const).map((name) => (
                <Pressable
                  key={name}
                  accessibilityRole="tab"
                  accessibilityState={{ selected: tab === name }}
                  onPress={() => setTab(name)}
                  style={[styles.tab, tab === name && styles.tabActive]}
                >
                  <Text style={[styles.tabText, tab === name && styles.tabTextActive]}>
                    {name === 'waiting' ? `Waiting (${records.length})` : `Sent (${sent.length})`}
                  </Text>
                </Pressable>
              ))}
            </View>

            {tab === 'sent' &&
              (sent.length ? (
                sent.map((entry) => (
                  <View key={entry.id} style={styles.row}>
                    <Ionicons name="checkmark-circle" size={22} color={colors.green700} />
                    <View style={{ flex: 1 }}>
                      <Text style={styles.name}>{entry.name}</Text>
                      <Text style={styles.muted}>Sent {when(entry.sentAt)}</Text>
                    </View>
                  </View>
                ))
              ) : (
                <Text style={styles.empty}>People you send appear here for 30 days.</Text>
              ))}
          </View>
        }
        ListEmptyComponent={
          tab === 'waiting' ? (
            <Text style={styles.empty}>No one waiting. Tap Add newcomer to register someone.</Text>
          ) : undefined
        }
        renderItem={({ item }) => <RecordRow record={item} onPress={() => open(item)} />}
      />
    </View>
  )
}

function RecordRow({ record, onPress }: { record: LocalRecord; onPress: () => void }) {
  const badge = STATE_BADGES[record.state]
  const name = displayName(record.values)
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`${name}, ${badge.label}`}
      onPress={onPress}
      android_ripple={{ color: colors.stone200 }}
      style={styles.row}
    >
      {record.photo ? (
        <Image source={{ uri: record.photo }} style={styles.avatar} />
      ) : (
        <View style={[styles.avatar, styles.initials]}>
          <Text style={{ color: colors.brand700, fontWeight: '700' }}>
            {(record.values.first_name?.[0] ?? '') + (record.values.surname?.[0] ?? '') || '?'}
          </Text>
        </View>
      )}
      <View style={{ flex: 1, gap: 4 }}>
        <Text style={styles.name} numberOfLines={1}>
          {name}
        </Text>
        <Badge label={badge.label} tone={badge.tone} />
        {record.state === 'needs_fixing' && record.problems[0] ? (
          <Text style={{ color: colors.red700, fontSize: 13 }} numberOfLines={2}>
            {describeProblem(record.problems[0])}
          </Text>
        ) : (
          <Text style={styles.muted}>Updated {when(record.updatedAt)}</Text>
        )}
      </View>
      <Ionicons name="chevron-forward" size={18} color={colors.stone400} />
    </Pressable>
  )
}

const styles = StyleSheet.create({
  card: {
    backgroundColor: colors.white,
    borderRadius: radius + 2,
    padding: space(4),
    gap: space(3),
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: colors.stone200,
  },
  statusRow: { flexDirection: 'row', alignItems: 'center', gap: space(2) },
  dot: { width: 10, height: 10, borderRadius: 5 },
  statusText: { fontSize: 14, color: colors.stone700, flex: 1 },
  counts: { fontSize: 18, fontWeight: '700', color: colors.stone900 },
  tabs: { flexDirection: 'row', backgroundColor: colors.stone200, borderRadius: radius, padding: 3 },
  tab: { flex: 1, paddingVertical: space(2.5), alignItems: 'center', borderRadius: radius - 2 },
  tabActive: { backgroundColor: colors.white },
  tabText: { fontSize: 15, fontWeight: '600', color: colors.stone600 },
  tabTextActive: { color: colors.brand700 },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space(3),
    backgroundColor: colors.white,
    padding: space(3),
    borderRadius: radius,
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: colors.stone200,
    overflow: 'hidden',
  },
  avatar: { width: 48, height: 48, borderRadius: 24, backgroundColor: colors.stone100 },
  initials: { alignItems: 'center', justifyContent: 'center', backgroundColor: colors.brand100 },
  name: { fontSize: 16, fontWeight: '600', color: colors.stone900 },
  muted: { fontSize: 13, color: colors.stone500 },
  empty: { textAlign: 'center', color: colors.stone500, padding: space(6), fontSize: 15 },
})
