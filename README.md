# LHMIS mobile app

An Android app, built with Flutter, for registering newcomers without a
connection. People are captured on the phone; once a record is submitted
(complete) it is sent to the LHMIS website by itself whenever the phone is online.

## How it works

- **Sign in** once with an LHMIS website account (super admin, admin or user;
  viewers cannot use the app). Signing in needs a connection; after that the
  app works offline. App sessions end after 30 days unused, or 90 days after
  signing in, or when an administrator ends them. Someone with a temporary
  password (a new account, or one an administrator reset) signs in with it and
  must choose their own password before using the app.
- **Add newcomer** opens the form, with the same fields, sections and
  required fields as the website, and a photo from the camera or the gallery.
  The photo is made small on the phone (longest side 1000 pixels, JPEG quality 80), as the website does.
  The form ends with an optional prayer request.
  - What is typed is kept on the phone automatically, as a draft, so nothing is
    lost if the phone closes the app (for example while the camera is open).
  - **Save as draft** keeps whatever was typed. Drafts are never sent.
  - **Submit** checks the form is complete and sends the record: straight
    away if the phone is online, otherwise as soon as the connection comes
    back or the app is next opened (sending happens while the app is open).
- Sending (automatic, or **Send now** on the home screen to retry) sends the
  submitted records, then their photos. Each record gets its own
  answer: sent records leave the phone (their names stay on the **Sent** tab
  for 90 days); a record the website refuses stays as **Needs fixing**, with
  the reason. Sending again after a lost reply never creates a second person,
  because each record keeps the id made on the phone.
- The pick-lists (titles, age groups, neighbourhoods…) are downloaded at
  sign-in and at every sync, so the form works offline.

### Protecting the data

- The records are kept in an encrypted database (SQLCipher); its key is in the
  phone's protected storage (Android Keystore).
- The app locks with the phone's fingerprint, face or PIN when opened and after
  two minutes away. Without a screen lock on the phone the app shows a warning.
- Signing out deletes everything the app holds. If the account is deactivated,
  or may no longer use the app, the next sync deletes everything too.
- If another person signs in on the same phone, the first person's unsent
  records are deleted (after a warning).
- Android backups of the app's data are switched off.

## Code

| Folder | What is there |
| --- | --- |
| `lib/models/member.dart` | Record states, the form's fields and the rules for Ready |
| `lib/services/` | The server API, sign-in, the encrypted database, photos, sync |
| `lib/ui/` | The screens: sign-in, home, newcomer form, settings, app lock |
| `test/` | Tests for the record rules and the sync logic |

## Server side

The server is the LHMIS project (`../web`, GitHub `SundayT29/LHMIS`). The
app uses these endpoints (see `LHMIS/backend/app/api/routers/auth.py` and
`sync.py`):

| Endpoint | Purpose |
| --- | --- |
| `POST /api/v1/auth/app/login` | Sign in; returns an access token and a renewal token |
| `POST /api/v1/auth/app/refresh` | New access token; a 401 says why the session ended (`reason`) |
| `POST /api/v1/auth/app/logout` | End the session |
| `GET /api/v1/codesets/`, `GET /api/v1/neighbourhoods/` | The pick-lists |
| `POST /api/v1/sync/members` | Up to 100 people, each checked and saved on its own |
| `POST /api/v1/sync/members/{id}/photo` | A person's photo |

## Developing

Needs Flutter 3.41 or later, and the Android SDK with an emulator (Android Studio).

```powershell
flutter pub get
flutter analyze
flutter test
```

To run on the emulator against a backend on this PC (the emulator calls this
PC `10.0.2.2`; development builds allow plain HTTP):

```powershell
flutter run --dart-define=API_URL=http://10.0.2.2:8000
```

Without `API_URL` the app talks to `https://lhmis.fastapicloud.dev`
(`lib/config.dart`). On a real phone on the same Wi-Fi, use the PC's address,
for example `http://192.168.1.20:8000`.

## Building the install file

Once, create the signing key (it is saved in `..\signing-key\`, outside
the project, so it is never uploaded):

```powershell
.\create-signing-key.ps1
```

Keep the key file and its password safe, with a copy off this PC: every update
must be signed with the same key, or phones refuse to install it.

Then, for each release:

```powershell
.\build-release.ps1
```

It asks for the key's password, builds, checks the APK is signed with the
release key and saves it as `release\lhmis-<version>.apk`. Share that file
with the collectors (WhatsApp, Drive, USB); Android asks to allow installing
from that source, and Play Protect may warn that the app is unknown.

Before each release:

- **App id:** `com.lighthouse.lhmis` cannot change once the app is on phones.
- **Version:** raise `version` in `pubspec.yaml` (the number after `+`) for
  every build given to phones.
- The app icon is generated from `assets/` with `dart run flutter_launcher_icons`.
