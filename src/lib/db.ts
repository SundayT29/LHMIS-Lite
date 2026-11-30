/**
 * The database on the phone, encrypted with SQLCipher. Its key is made on
 * first use and kept in the phone's protected storage, so the file is
 * unreadable if copied off the phone.
 */
import * as Crypto from 'expo-crypto'
import * as SecureStore from 'expo-secure-store'
import * as SQLite from 'expo-sqlite'

const KEY_NAME = 'lhmis.database-key'
const FILE = 'lhmis.db'

// Each entry upgrades the database by one version (PRAGMA user_version).
const MIGRATIONS = [
  `CREATE TABLE records (
     id TEXT PRIMARY KEY NOT NULL,
     state TEXT NOT NULL,
     owner TEXT NOT NULL,
     values_json TEXT NOT NULL,
     photo TEXT,
     problems_json TEXT NOT NULL DEFAULT '[]',
     created_at TEXT NOT NULL,
     updated_at TEXT NOT NULL
   );
   CREATE TABLE sent (
     id TEXT PRIMARY KEY NOT NULL,
     name TEXT NOT NULL,
     owner TEXT NOT NULL,
     sent_at TEXT NOT NULL
   );
   CREATE TABLE reference (
     key TEXT PRIMARY KEY NOT NULL,
     json TEXT NOT NULL
   );`,
]

async function databaseKey(): Promise<string> {
  let key = await SecureStore.getItemAsync(KEY_NAME)
  if (!key) {
    key = Array.from(Crypto.getRandomBytes(32), (byte) => byte.toString(16).padStart(2, '0')).join('')
    await SecureStore.setItemAsync(KEY_NAME, key)
  }
  return key
}

async function open(): Promise<SQLite.SQLiteDatabase> {
  const db = await SQLite.openDatabaseAsync(FILE)
  // Must come first. The key is hex, so it needs no quoting beyond the quotes.
  await db.execAsync(`PRAGMA key = '${await databaseKey()}'`)
  const row = await db.getFirstAsync<{ user_version: number }>('PRAGMA user_version')
  for (let version = row?.user_version ?? 0; version < MIGRATIONS.length; version++) {
    await db.withTransactionAsync(async () => {
      await db.execAsync(MIGRATIONS[version])
      await db.execAsync(`PRAGMA user_version = ${version + 1}`)
    })
  }
  return db
}

let opening: Promise<SQLite.SQLiteDatabase> | null = null

export function database(): Promise<SQLite.SQLiteDatabase> {
  opening ??= open().catch((error) => {
    opening = null
    throw error
  })
  return opening
}
