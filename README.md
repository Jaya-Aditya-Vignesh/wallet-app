# Wallet Local

Offline-first personal finance & expense tracker (**Android + Windows Desktop**) built with **Flutter**, **Riverpod**, **SQLite (`sqflite` / `sqflite_common_ffi`)**, and **Device-Owned Delta Sync over Google Drive `appDataFolder`**.

## Key Features
- **Local-First SQLite Schema:** UUID v4 primary keys, UTC epoch ms `updated_at`, soft deletes (`is_deleted`), and linked `transfer_out` / `transfer_in` legs (`transfer_pair_id`).
- **Device-Owned Delta Sync:** Each device writes only to `changes_<device_id>.jsonl` and syncs inside Google Drive's hidden `appDataFolder` (Last-Write-Wins merge, `external_id` collision safety, zero raw `.db` uploads).
- **Wallet Importer (CSV / XLSX):** Exact 10-column schema (`id`, `date`, `account`, `category`, `type`, `transfer`, `amount`, `payment_type`, `note`, `labels`) with dry-run preview, deduplication, ±60s transfer pairing, and automatic parent category/subcategory organization.
- **Responsive Material 3 UI:** Dashboard, Add/Edit Transaction (with arithmetic numpad), Analytics (`fl_chart`) with **Category → Subcategory → Records** drill-down, Accounts & Categories Manager, and Settings / Backup Export.

## Setup
1. Copy [dart_defines.example.json](dart_defines.example.json) to `dart_defines.json` (git-ignored) and fill in your Windows Desktop OAuth Client ID & Secret.
2. See [docs/GOOGLE_OAUTH_SETUP.md](docs/GOOGLE_OAUTH_SETUP.md) for Google Cloud Console setup (`drive.appdata` scope).
3. Run tests: `flutter test`
4. Run Windows: `flutter run -d windows --dart-define-from-file=dart_defines.json`
5. Update permanent Windows install: `powershell -ExecutionPolicy Bypass -File .\scripts\install_windows.ps1`
6. Run Android: `flutter run --release`
