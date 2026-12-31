# Wallet Local

Offline-first personal finance & expense tracker built with **Flutter**, **Riverpod**, **SQLite** (`sqflite` / `sqflite_common_ffi`), and **device-owned delta sync** over Google Drive's hidden `appDataFolder`. Designed for **Windows Desktop** and **Android** with zero cloud backend required.

---

## Features

### Transactions & Record Entry
- **Redesigned Add / Edit Record modal** with mode-tinted hero amount display (**Expense**, **Income**, **Transfer**).
- **Dynamic currency symbol** synced to the selected account (`INR`, `USD`, `EUR`, `GBP`, `AED`, `SGD`, `JPY`, `AUD`, `CAD`).
- **Quick inline calculator keypad** with live expression evaluation (`+`, `-`, `*`, `/`, e.g., `120+45` → `= ₹165`).
- **1-tap account chips** (or searchable modal picker for 6+ accounts) and a connected **From → To** transfer card with a **Swap (`⇅`)** button.
- **Linked transfers**: stored as paired `transfer_out` and `transfer_in` records (`transfer_pair_id`) so account balances stay exact and transfers are excluded from income/expense analytics.
- **Grouped details card**: quick `Today` / `Yest.` date shortcuts, custom date/time picker, payee/merchant, note, payment method chips, and **labels/tags** with 1-tap suggestions from existing tags.

### Searchable Category & Subcategory Picker
- **Two-step browse experience**: vibrant **parent category grid** with colored icon badges and subcategory count pills, drilling smoothly into subcategories with a breadcrumb header and an option to pick the parent directly (*General*).
- **Live search** across both parent categories and subcategories (showing parent context on matches).
- **Quick create**: create new categories or subcategories directly inside the picker without leaving the record form.
- Reused in the **Dashboard filter bar** so filtering by category/subcategory works the same way.

### Themes & Appearance
- **Mode switching**: **System**, **Light**, and **Dark** themes.
- **6 curated palettes**: **Emerald**, **Ocean**, **Indigo**, **Sunset**, **Rose**, and **Forest**, each with tailored light/dark surface hierarchies, hero gradients, and semantic finance colors.
- **Persisted locally** in `theme_preferences.json` alongside app support files (no schema change, no sync pollution).
- Accessible from **Settings → Appearance & Themes**, the **Dashboard** app bar (palette & dark/light quick toggle), and the desktop navigation rail.

### Dashboard & Analytics
- **Net Worth Hero Card** displaying combined balance, account count, and current month **Income**, **Expense**, and **Net**.
- **Interactive Account Cards** with 1-tap filtering by account.
- **Date-grouped Transaction Feed** with daily non-transfer totals, `Parent › Subcategory` breadcrumbs, search, date-range, type, account, category, and label filters.
- **Analytics (`fl_chart`)** with selectable time windows (**This Month**, **3 Months**, **6 Months**, **1 Year**, **All Time**):
  - KPI grid (**Income**, **Expense**, **Net Cash Flow**, **Savings Rate**).
  - **Category → Subcategory → Inline Records** drill-down donut chart and progress breakdown.
  - **Monthly Cash Flow** grouped bar chart.
  - **Net Worth Trend** curved line chart.

### Accounts, Categories, Import & Backup
- **Accounts & Categories Manager** with combined balance header, account CRUD (with type & currency), live category search, expandable parent/subcategory cards, and one-tap **Organize** migration into Wallet hierarchy groups.
- **Wallet CSV / XLSX Importer**: supports the 10-column schema (`id`, `date`, `account`, `category`, `type`, `transfer`, `amount`, `payment_type`, `note`, `labels`) with:
  - **Dry-run preview** (projected balances, new accounts/categories, duplicates, row errors) before committing.
  - Safe deduplication via `external_id`.
  - Automatic ±60-second transfer leg pairing.
  - Automatic parent category/subcategory organization.
- **Local Backup & Export**: export active transactions as a 10-column **CSV** or a complete **JSON snapshot** (including soft-deleted records).

---

## Architecture & Sync

Wallet Local is strictly **local-first** — SQLite stays exclusively on your device and raw `.db` files are never uploaded.

- **Schema** (`lib/data/db/app_database.dart`):
  - `accounts`, `categories`, `transactions`, and `sync_meta` tables.
  - UUID v4 primary keys, UTC epoch-millisecond `updated_at`, and soft deletes (`is_deleted = 1`).
- **Device-Owned Delta Sync** (`lib/data/sync/`):
  - Each installation generates a persistent UUID (`device_id.txt`).
  - Every local mutation appends a JSON line to that device's own log: `delta/changes_<device_id>.jsonl`.
  - Sync uses **only** Google Drive's restricted `https://www.googleapis.com/auth/drive.appdata` scope.
  - Each device writes only its own remote delta file and replays other devices' logs with **Last-Write-Wins (LWW)** conflict resolution and `external_id` collision handling.

```text
lib/
├── core/                      # Constants, currency formatting, device ID, themes & preferences
├── data/
│   ├── db/                    # SQLite database, DAOs, and append-only delta log writer
│   ├── importer/              # Wallet CSV/XLSX importer & CSV/JSON backup exporter
│   ├── models/                # Account, Category, TransactionRecord, DeltaEvent, taxonomy
│   └── sync/                  # Google OAuth service, Drive appDataFolder client, delta engine
├── providers/                 # Riverpod providers & controllers (data, analytics, sync, theme)
├── ui/
│   ├── accounts_categories/   # Accounts & Categories manager screen
│   ├── analytics/             # Charts & category → subcategory → records drill-down
│   ├── dashboard/             # Net worth hero, account strip, filters, grouped transactions
│   ├── settings_import/       # Appearance, Drive sync, CSV/XLSX import, backup export
│   ├── shell/                 # Responsive NavigationRail (desktop) / NavigationBar (mobile)
│   ├── transactions/          # Add/Edit Record modal & searchable Category/Subcategory picker
│   └── widgets/               # Reusable Theme Picker sheet & appearance controls
└── main.dart
```

---

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart SDK `^3.9.2`)
- **Windows builds:** Visual Studio with **Desktop development with C++**
- **Android builds:** Android SDK (`platform-tools` / `adb`)
- *(Optional, for Google Drive Sync)* A Google Cloud project with the Drive API enabled — see [docs/GOOGLE_OAUTH_SETUP.md](docs/GOOGLE_OAUTH_SETUP.md).

---

## Getting Started

1. **Install dependencies**
   ```powershell
   flutter pub get
   ```

2. **Configure Windows Desktop OAuth (optional, required for Drive sync on Windows)**
   Copy [dart_defines.example.json](dart_defines.example.json) to `dart_defines.json` (git-ignored) and fill in your Google Desktop OAuth credentials:
   ```json
   {
     "GOOGLE_WINDOWS_CLIENT_ID": "YOUR_CLIENT_ID.apps.googleusercontent.com",
     "GOOGLE_WINDOWS_CLIENT_SECRET": "YOUR_CLIENT_SECRET"
   }
   ```
   Follow [docs/GOOGLE_OAUTH_SETUP.md](docs/GOOGLE_OAUTH_SETUP.md) for Google Cloud Console setup.

3. **Verify code & run tests**
   ```powershell
   dart analyze lib test
   flutter test
   ```

---

## Running & Installing

### Windows Desktop

- **Development run:**
  ```powershell
  flutter run -d windows --dart-define-from-file=dart_defines.json
  ```

- **Build & permanently install Release app (updates shortcuts, preserves `%APPDATA%` data):**
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\install_windows.ps1
  ```
  Installs to `%LOCALAPPDATA%\Programs\Wallet Local` and creates **Wallet Local** shortcuts on the Desktop and Start Menu.

### Android

> Android does **not** need `--dart-define-from-file=dart_defines.json` (that file is only for Windows Desktop OAuth).

- **Build release APK:**
  ```powershell
  flutter build apk --release
  ```
  Output: `build\app\outputs\flutter-apk\app-release.apk`

- **Update an existing install in place (preserves SQLite data & Drive sign-in):**
  ```powershell
  adb install -r --user 0 build\app\outputs\flutter-apk\app-release.apk
  ```
  *(If `adb` is not on your `PATH`, call it directly from your SDK, e.g., `D:\Android\Sdk\platform-tools\adb.exe`.)*

- **Direct USB run:**
  ```powershell
  flutter run --release
  ```
  > **Tip:** Do **not** uninstall before updating, or Android will clear local SQLite data. If your launcher shows a duplicate home screen icon after `flutter run`, long-press the extra shortcut and choose **Remove** (not Uninstall).

---

## Local Data Locations

App data is stored locally and is **never** wiped when updating the Windows or Android app:

- **Windows:** `%APPDATA%\com.localwallet\wallet_clone\`
- **Android:** Internal app storage (`com.localwallet.wallet_clone`)

Key files stored locally:
| File | Purpose |
| --- | --- |
| `wallet_clone.db` | Local SQLite database |
| `device_id.txt` | Permanent UUID v4 identifying this installation |
| `delta/changes_<device_id>.jsonl` | Append-only delta log synced via Google Drive `appDataFolder` |
| `theme_preferences.json` | Saved theme mode and accent palette |

---

## Security & Privacy

- Never commit `dart_defines.json` (already excluded in [.gitignore](.gitignore)).
- Google Drive sync uses **only** `drive.appdata` — the app cannot read, list, or modify any other files in your Drive.
- No analytics, telemetry, or third-party backend servers are included.
