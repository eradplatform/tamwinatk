# Google Cloud OAuth Setup — Universal Grocery ERP

This guide lists the OAuth 2.0 configuration required for independent Google Sign-In and Sign-Up across Android, Web, and Windows Desktop.

## 1. Google Cloud Project & OAuth Consent Screen
1. Create or select a Google Cloud Project in [Google Cloud Console](https://console.cloud.google.com/).
2. Navigate to **APIs & Services → OAuth consent screen**.
3. Choose **External** (or Internal for Google Workspace) and configure:
   - **App name:** `Universal Grocery ERP`
   - **Scopes:** `openid`, `email`, `profile`
   - **Test users:** Add test Google accounts while in Testing mode.

## 2. Android OAuth Client ID
1. Navigate to **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Application type: **Android**.
3. **Package name:** `com.universalgrocery.erp`
4. **SHA-1 certificate fingerprint (Debug):**
   `B1:80:21:68:FB:73:CC:C3:E1:E5:B2:25:A1:2A:4B:47:34:17:36:59`
5. For release builds, add your **Release Keystore SHA-1** as well.

## 3. Web OAuth Client ID
1. Create an OAuth client ID of type **Web application**.
2. Add **Authorized JavaScript origins** (e.g. `http://localhost:8080` for local dev, `https://your-domain.com` for production).
3. Pass the Web Client ID to Flutter Web via `web/index.html` (`google-signin-client_id` meta tag) or `--dart-define=GOOGLE_WEB_CLIENT_ID=<YOUR_WEB_CLIENT_ID>`.

## 4. Windows Desktop OAuth (PKCE)
1. Create an OAuth client ID of type **Desktop app** (or Web app with loopback redirect).
2. Loopback redirect URI: `http://127.0.0.1:<ephemeral-port>/callback` using Authorization Code flow with PKCE (`S256`).

## 5. Backend Accepted Audiences (`apps/grocery-backend/.env`)
Set `GOOGLE_CLIENT_ID` to a comma-separated list of all accepted OAuth Client IDs (Android, Web, Desktop) without committing secrets to Git:

```env
GOOGLE_CLIENT_ID=<WEB_CLIENT_ID>,<ANDROID_CLIENT_ID>,<DESKTOP_CLIENT_ID>
```
