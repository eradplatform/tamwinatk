# Google sign-in setup

The app signs in and registers with a Google account. Facebook and Twitter were removed.

## How it works

1. The app gets a Google ID token from Google.
2. The app sends the token to `POST /api/v1/auth/google` (login) or
   `POST /api/v1/auth/google/register` (new store).
3. The backend checks the token with Google, then makes the normal session
   (access JWT + refresh token). Google is only the proof of identity.

Login needs an existing store user with the same email.
Register makes a new store with the Google name and email, and a random password.
The user can later use "Forgot password" to set a password.

## Steps in Google Cloud Console

1. Open <https://console.cloud.google.com> and make a project.
2. Go to **APIs & Services → OAuth consent screen**. Pick **External**.
   Add the app name and your support email, then save.
   While the app is in **Testing**, add the Google accounts you will use under
   **Test users**. Other accounts get an error.
3. Go to **Credentials → Create credentials → OAuth client ID**.
4. Pick **Web application**. In **Authorized JavaScript origins** add the site
   where the web app runs, for example:
   - `http://localhost:8085`
   - `http://127.0.0.1:8085`
   - your real HTTPS domain when you publish.
   Copy the client ID. It looks like `1234567890-abc.apps.googleusercontent.com`.
5. Make a second client ID for **Android**:
   - Package name: `com.example.grocery_erp`
   - SHA-1: run this command and copy the SHA1 line:

     ```
     keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
     ```

     This machine's debug SHA-1 is:
     `B1:80:21:68:FB:73:CC:C3:E1:E5:B2:25:A1:2A:4B:47:34:17:36:59`

     For a release APK use the SHA-1 of your release keystore.
     The Google Cloud Android client must hold the SHA-1 of the keystore that
     signs the APK you install, or sign-in fails with an API error.
   - Android client ID for this project:
     `1047697654798-o5kccgocierenol2bege5sot3tnn01r5.apps.googleusercontent.com`
     The app does not need it at build time. The Android plugin finds it by
     package name and SHA-1, and the ID token audience stays the web client ID.

6. Make a third client ID for **Desktop app** (the Windows EXE):
   - Application type: **Desktop app**
   - Copy the client ID and the client secret. Google treats this secret as a
     public value for installed apps.
   - No redirect URI to add. Google accepts a local address on any port for this
     type, for example `http://127.0.0.1:53412/oauth2/callback`.

## Backend setting

Add the client ID to `apps/backend/.env`:

```
GOOGLE_CLIENT_ID=1234567890-abc.apps.googleusercontent.com
```

Put more IDs on the same line, separated by a comma, if the web and Android
client IDs are different:

```
GOOGLE_CLIENT_ID=<web client id>,<android client id>,<desktop client id>
```

Current value in `apps/backend/.env`:

```
GOOGLE_CLIENT_ID=1047697654798-6onm03laqh31ug0r48g6q7o91t4hdcn1.apps.googleusercontent.com,1047697654798-o5kccgocierenol2bege5sot3tnn01r5.apps.googleusercontent.com
```

The desktop client ID must be in this list, because the backend checks the
`aud` value of every Google ID token.

Restart the backend after the change.

## Build commands

The app needs the web client ID at build time:

```
flutter build web  --release --dart-define=GOOGLE_CLIENT_ID=<web client id>
flutter build apk  --release --dart-define=GOOGLE_CLIENT_ID=<web client id>
```

Android uses the web client ID as the server audience. Google matches the
Android app by package name and SHA-1.

The Windows EXE uses the browser flow, so it needs the desktop client:

```
flutter build windows --release --dart-define=GOOGLE_DESKTOP_CLIENT_ID=<desktop client id> --dart-define=GOOGLE_DESKTOP_CLIENT_SECRET=<desktop client secret>
```

With `flutter run -d windows`, pass the same two defines after `--dart-define`.

The EXE needs the Visual Studio **Desktop development with C++** workload to
build.

## Notes

- Without `GOOGLE_CLIENT_ID`, the Google button is hidden and the email and
  password login still works.
- Web builds use Google's own button. Browsers block account pickers that are
  not opened by that button.
- The Windows EXE opens your normal web browser. Pick the Google account there,
  then return to the app. The button shows a spinner until Google answers.
- The Windows EXE button is hidden when `GOOGLE_DESKTOP_CLIENT_ID` is not set.
