# LHMIS mobile app

An Android app for registering newcomers without a connection. People are
captured on the phone and sent to the LHMIS website only when the collector
taps **Sync**.

## How it works

- **Sign in** once with an LHMIS website account (super admin, admin or user;
  viewers cannot use the app). Signing in needs a connection; after that the
  app works offline. App sessions end after 30 days unused, or 90 days after
  signing in, or when an administrator ends them.
- **Add newcomer** opens the form, with the same fields, sections and
  required fields as the website, and a camera photo. The photo is made small
  on the phone (longest side 1000 pixels, JPEG), as the website does.
  - **Save as draft** keeps whatever was typed. Drafts are never sent.
  - **Save** checks the form and marks the record **Ready**.
- **Sync** sends the Ready records, then their photos. Each record gets its own
  answer: sent records leave the phone (their names stay on the **Sent** tab
  for 30 days); a record the website refuses stays as **Needs fixing**, with
  the reason. Sending again after a lost reply never creates a second person,
  because each record keeps the id made on the phone.
- The pick-lists (titles, age groups, neighbourhoods…) are downloaded at
  sign-in and at every sync, so the form works offline.

### Protecting the data

- The records are kept in an encrypted database (SQLCipher); its key is in the
  phone's protected storage.
- The app locks with the phone's fingerprint, face or PIN when opened and after
  two minutes away. Without a screen lock on the phone the app shows a warning.
- Signing out deletes everything the app holds. If the account is deactivated,
  or may no longer use the app, the next sync deletes everything too.
- If another person signs in on the same phone, the first person's unsent
  records are deleted (after a warning).

## Server side

The server is the LHMIS project (`../LHMIS`, GitHub `SundayT29/LHMIS`). The
app uses these endpoints (see `LHMIS/backend/app/api/routers/auth.py` and
`sync.py`):

| Endpoint | Purpose |
| --- | --- |
| `POST /api/v1/auth/app/login` | Sign in; returns an access token and a renewal token |
| `POST /api/v1/auth/app/refresh` | New access token; a 401 says why the session ended (`reason`) |
| `POST /api/v1/auth/app/logout` | End the session |
| `POST /api/v1/sync/members` | Up to 100 people, each checked and saved on its own |
| `POST /api/v1/sync/members/{id}/photo` | A person's photo |

## Developing

Needs Node 22, the Android SDK with an emulator (Android Studio), and JDK 17.
The LHMIS project must sit next to this folder (`../LHMIS`), with its
frontend packages installed, for `npm run api:types`.

```powershell
npm install
npm run api:types      # after the API changes; reads ../LHMIS/frontend/openapi.json
npm test
npm run typecheck
npm run lint
```

To run on the emulator against a backend on this PC:

```powershell
$env:JAVA_HOME = 'C:\Program Files\Java\jdk-17'
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
$env:EXPO_PUBLIC_API_URL = 'http://10.0.2.2:8000'   # the emulator's name for this PC
npx expo run:android
```

Without `EXPO_PUBLIC_API_URL` the app talks to `https://lhmis.fastapicloud.dev`
(set in `app.json`, `extra.apiUrl`). On a real phone on the same Wi-Fi, use the
PC's address instead, for example `http://192.168.1.20:8000`.

The app uses native modules (encrypted database, camera, fingerprint), so it
runs as a development build, not in Expo Go.

## Building the install file

With a free Expo account (`npx eas-cli@latest login` once):

```powershell
npx eas-cli@latest build --platform android --profile preview
```

This builds an APK in the cloud and gives a link to download it. Share the
link with the collectors and install it on their phones (Android asks to allow
installing from that source). `production` builds the bundle for the Play
Store, if the app is ever published there.

Before the first release, check `android.package` in `app.json`
(`com.lighthouse.lhmis`): it cannot change once the app is installed on phones.
