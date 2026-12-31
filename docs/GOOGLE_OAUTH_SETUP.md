# Google Cloud OAuth Setup Guide (`drive.appdata`)

This app uses **Device-Owned Delta Sync** inside Google Drive's hidden `appDataFolder` using **only** the restricted scope:

```text
https://www.googleapis.com/auth/drive.appdata
```

It cannot read, modify, or see any other files in your Google Drive.

---

## 1. Create a Google Cloud Project & Enable Drive API

1. Open [Google Cloud Console](https://console.cloud.google.com/).
2. Create a new project (e.g., `Wallet Local Sync`).
3. Go to **APIs & Services → Library**.
4. Search for **Google Drive API** and click **Enable**.

---

## 2. Configure the OAuth Consent Screen

1. Go to **APIs & Services → OAuth consent screen** (or **Google Auth Platform**).
2. Choose **External** (or Internal if using Google Workspace) and fill in:
   - App name: `Wallet Local`
   - User support email & Developer contact email: your email.
3. Under **Scopes**, click **Add or Remove Scopes** and add:
   - `https://www.googleapis.com/auth/drive.appdata`
4. Under **Test users** (while in Testing mode), add your own Google email address(es).
   - *Note:* Staying in **Testing** mode is completely free and requires zero Google verification for personal use. (Be aware Google may expire refresh tokens after 7 days in Testing mode unless you re-authorize or publish the app for personal use.)

---

## 3. Create the Android OAuth Client ID

1. Find your Android app's SHA-1 fingerprint:
   - **Debug keystore (PowerShell):**
     ```powershell
     keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
     ```
   - **Release keystore:** replace the keystore path and alias with your signing key.
2. In Cloud Console, go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
3. Select **Android**.
4. Enter:
   - **Package name:** `com.localwallet.wallet_clone` (verify in `android/app/build.gradle.kts` under `applicationId`).
   - **SHA-1 certificate fingerprint:** paste from step 1.
5. Click **Create**. (No `google-services.json` is strictly required for `google_sign_in` with Drive scope, as long as the package name + SHA-1 match.)

---

## 4. Create the Windows Desktop OAuth Client ID

1. Go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Select **Desktop app**.
3. Name it `Wallet Local Windows` and click **Create**.
4. Copy the generated **Client ID** and **Client Secret**.
   - *Never commit these secrets into git.*

---

## 5. Run or Build Windows With `--dart-define`

### Development Run
```powershell
flutter run -d windows `
  --dart-define=GOOGLE_WINDOWS_CLIENT_ID="YOUR_CLIENT_ID.apps.googleusercontent.com" `
  --dart-define=GOOGLE_WINDOWS_CLIENT_SECRET="YOUR_CLIENT_SECRET"
```

### Release Build
```powershell
flutter build windows --release `
  --dart-define=GOOGLE_WINDOWS_CLIENT_ID="YOUR_CLIENT_ID.apps.googleusercontent.com" `
  --dart-define=GOOGLE_WINDOWS_CLIENT_SECRET="YOUR_CLIENT_SECRET"
```

Alternatively, store them in a git-ignored `dart_defines.json` file:
```json
{
  "GOOGLE_WINDOWS_CLIENT_ID": "YOUR_CLIENT_ID.apps.googleusercontent.com",
  "GOOGLE_WINDOWS_CLIENT_SECRET": "YOUR_CLIENT_SECRET"
}
```
and run:
```powershell
flutter run -d windows --dart-define-from-file=dart_defines.json
```

---

## 6. How Sync Works Across Your Devices

- Each installation creates a permanent UUID `device_id` stored locally in its app support directory (`device_id.txt`).
- Every write commits to local SQLite first, then appends one JSON line to `changes_<device_id>.jsonl`.
- On **app launch** (if already signed in) or when clicking **Sync Now**:
  1. **Push:** uploads/updates only *this* device's `changes_<device_id>.jsonl` in `appDataFolder`.
  2. **Pull:** downloads every *other* device's `changes_*.jsonl` in `appDataFolder`.
  3. **Merge (LWW):** skips lines up to `last_processed_line`, merges new lines in a single SQLite transaction (`incoming.updated_at > local.updated_at` wins), and safely resolves `external_id` collisions if both devices imported the same Wallet export independently.
