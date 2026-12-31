import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/currency_formatter.dart';
import '../../core/theme.dart';
import '../../data/importer/wallet_importer.dart';
import '../../providers/app_providers.dart';
import '../widgets/theme_picker_sheet.dart';

class SettingsImportScreen extends ConsumerStatefulWidget {
  const SettingsImportScreen({super.key});

  @override
  ConsumerState<SettingsImportScreen> createState() =>
      _SettingsImportScreenState();
}

class _SettingsImportScreenState extends ConsumerState<SettingsImportScreen> {
  WalletImportPreview? _preview;
  bool _busyImport = false;
  bool _busyExport = false;
  String? _statusMessage;

  Future<void> _pickAndPreviewWalletFile() async {
    setState(() {
      _busyImport = true;
      _statusMessage = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        return;
      }
      final picked = result.files.first;
      final importer = ref.read(appServicesProvider).importer;
      WalletImportPreview preview;
      if (picked.bytes != null) {
        preview = await importer.previewBytes(
          fileName: picked.name,
          bytes: picked.bytes!,
        );
      } else if (picked.path != null) {
        preview = await importer.previewFile(File(picked.path!));
      } else {
        throw StateError('Could not read the selected file.');
      }
      if (mounted) {
        setState(() => _preview = preview);
      }
    } catch (e) {
      _showSnack('Import preview failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyImport = false);
    }
  }

  Future<void> _commitImport() async {
    final preview = _preview;
    if (preview == null) return;
    setState(() => _busyImport = true);
    try {
      final result =
          await ref.read(appServicesProvider).importer.commitPreview(preview);
      bumpDataRevision(ref);
      if (mounted) {
        setState(() {
          _preview = null;
          _statusMessage =
              'Imported ${result.transactionsImported} records '
              '(${result.accountsCreated} new accounts, '
              '${result.categoriesCreated} new categories, '
              '${result.transfersPaired} transfers paired, '
              '${result.duplicatesSkipped} duplicates skipped).';
        });
      }
      _showSnack('Wallet import complete!');
    } catch (e) {
      _showSnack('Import failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyImport = false);
    }
  }

  Future<void> _exportBackup({required bool asJson}) async {
    setState(() => _busyExport = true);
    try {
      final exporter = ref.read(appServicesProvider).exporter;
      final content = asJson ? await exporter.exportJson() : await exporter.exportCsv();
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final fileName =
          asJson ? 'wallet_backup_$stamp.json' : 'wallet_export_$stamp.csv';

      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: asJson ? 'Save JSON Backup' : 'Save CSV Export',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [asJson ? 'json' : 'csv'],
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (savedPath != null && savedPath.isNotEmpty) {
        final file = File(savedPath);
        if (!await file.exists()) {
          await file.writeAsString(content, flush: true);
        }
        _showSnack('Saved backup to $savedPath');
      }
    } catch (e) {
      _showSnack('Export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyExport = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(appServicesProvider);
    final syncState = ref.watch(syncControllerProvider);
    final themeSettings = ref.watch(themeSettingsProvider);
    final themeController = ref.read(themeSettingsProvider.notifier);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 920;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Import')),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          isWide ? 24 : 16,
          12,
          isWide ? 24 : 16,
          48,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 0. Appearance & Themes
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 19,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                              child: const Icon(Icons.palette_outlined, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Appearance & Themes',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    'Personalize light/dark mode and accent palette.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ThemeAppearanceControls(
                          settings: themeSettings,
                          onModeChanged: themeController.setMode,
                          onPaletteChanged: themeController.setPalette,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 1. Google Drive Sync & Device Identity
                _SyncSettingsCard(
                  deviceId: services.deviceId,
                  syncState: syncState,
                  onSignIn: () =>
                      ref.read(syncControllerProvider.notifier).signIn(),
                  onCancelSignIn: () =>
                      ref.read(syncControllerProvider.notifier).cancelSignIn(),
                  onSignOut: () =>
                      ref.read(syncControllerProvider.notifier).signOut(),
                  onSyncNow: () =>
                      ref.read(syncControllerProvider.notifier).syncNow(),
                  onCopyDeviceId: () {
                    Clipboard.setData(ClipboardData(text: services.deviceId));
                    _showSnack('Device ID copied to clipboard.');
                  },
                ),
                const SizedBox(height: 16),

                // 2. Wallet Importer
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.file_upload_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Import from Wallet (CSV / XLSX)',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Supports the exact 10-column schema: id, date, account, category, type, transfer, amount, payment_type, note, labels. Duplicates are skipped safely via external_id.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed:
                                  _busyImport ? null : _pickAndPreviewWalletFile,
                              icon: _busyImport
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.upload_file),
                              label: const Text('Choose CSV / XLSX File'),
                            ),
                            if (_preview != null)
                              OutlinedButton(
                                onPressed: _busyImport
                                    ? null
                                    : () => setState(() => _preview = null),
                                child: const Text('Discard Preview'),
                              ),
                          ],
                        ),
                        if (_statusMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: context.financeColors.income
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  color: context.financeColors.income,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(_statusMessage!)),
                              ],
                            ),
                          ),
                        ],
                        if (_preview != null) ...[
                          const SizedBox(height: 16),
                          _ImportDryRunPreview(
                            preview: _preview!,
                            busy: _busyImport,
                            onCommit: _commitImport,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 3. Local Backup Export
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.download_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Local Backup & Export',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Export active transactions as a 10-column CSV or create a complete JSON snapshot including soft-deleted records.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _busyExport
                                  ? null
                                  : () => _exportBackup(asJson: false),
                              icon: const Icon(Icons.table_chart_outlined),
                              label: const Text('Export CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busyExport
                                  ? null
                                  : () => _exportBackup(asJson: true),
                              icon: const Icon(Icons.data_object_outlined),
                              label: const Text('Export Full JSON Backup'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SyncSettingsCard extends StatelessWidget {
  const _SyncSettingsCard({
    required this.deviceId,
    required this.syncState,
    required this.onSignIn,
    required this.onCancelSignIn,
    required this.onSignOut,
    required this.onSyncNow,
    required this.onCopyDeviceId,
  });

  final String deviceId;
  final SyncUiState syncState;
  final VoidCallback onSignIn;
  final VoidCallback onCancelSignIn;
  final VoidCallback onSignOut;
  final VoidCallback onSyncNow;
  final VoidCallback onCopyDeviceId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lastSyncedLabel = syncState.lastSyncedAtMs != null
        ? DateFormat('d MMM y, HH:mm:ss').format(
            DateTime.fromMillisecondsSinceEpoch(
              syncState.lastSyncedAtMs!,
              isUtc: true,
            ).toLocal(),
          )
        : 'Never';

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  syncState.auth.isSignedIn
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                  color: syncState.auth.isSignedIn
                      ? context.financeColors.income
                      : scheme.outline,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Google Drive Delta Sync (appDataFolder)',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  label: Text(
                    syncState.auth.isSignedIn ? 'Connected' : 'Disconnected',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Only your device-owned append-only delta log (changes_<device_id>.jsonl) is synced inside Drive\'s hidden appDataFolder. SQLite stays strictly local.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Device ID',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        Text(
                          deviceId,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy Device ID',
                    onPressed: onCopyDeviceId,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Account: ${syncState.auth.displayName ?? syncState.auth.email ?? 'Not connected'}  ·  Last sync: $lastSyncedLabel',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (syncState.lastReport != null) ...[
              const SizedBox(height: 6),
              Text(
                'Last report: pushed ${syncState.lastReport!.pushedBytes} bytes · '
                'checked ${syncState.lastReport!.remoteDevicesChecked} remote device(s) · '
                'applied ${syncState.lastReport!.eventsApplied}, skipped ${syncState.lastReport!.eventsSkipped}.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
            if (syncState.lastError != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  syncState.lastError!,
                  style: TextStyle(color: scheme.onErrorContainer, fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (syncState.isAuthenticating) ...[
                  FilledButton.icon(
                    onPressed: null,
                    icon: const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    label: const Text('Waiting for browser sign-in...'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onCancelSignIn,
                    icon: const Icon(Icons.close),
                    label: const Text('Cancel'),
                  ),
                ] else if (!syncState.auth.isSignedIn)
                  FilledButton.icon(
                    onPressed: syncState.isSyncing ? null : onSignIn,
                    icon: const Icon(Icons.login),
                    label: const Text('Connect Google Drive'),
                  )
                else ...[
                  FilledButton.icon(
                    onPressed: syncState.isSyncing ? null : onSyncNow,
                    icon: syncState.isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.sync),
                    label: Text(syncState.isSyncing ? 'Syncing...' : 'Sync Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: syncState.isSyncing ? null : onSignOut,
                    icon: const Icon(Icons.logout),
                    label: const Text('Disconnect'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportDryRunPreview extends StatelessWidget {
  const _ImportDryRunPreview({
    required this.preview,
    required this.busy,
    required this.onCommit,
  });

  final WalletImportPreview preview;
  final bool busy;
  final VoidCallback onCommit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dry-Run Preview: ${preview.sourceFileName}',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PreviewChip(label: 'Total rows', value: '${preview.totalRows}'),
              _PreviewChip(
                label: 'To import',
                value: '${preview.newTransactions.length}',
              ),
              _PreviewChip(
                label: 'Duplicates skipped',
                value: '${preview.duplicatesSkipped}',
              ),
              _PreviewChip(
                label: 'Transfers paired',
                value: '${preview.transfersPaired}',
              ),
              _PreviewChip(
                label: 'New accounts',
                value: '${preview.newAccounts.length}',
              ),
              _PreviewChip(
                label: 'New categories',
                value: '${preview.newCategories.length}',
              ),
              if (preview.errors.isNotEmpty)
                _PreviewChip(
                  label: 'Row errors',
                  value: '${preview.errors.length}',
                  isError: true,
                ),
            ],
          ),
          if (preview.newAccounts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'New accounts: ${preview.newAccounts.map((a) => a.name).join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (preview.newCategories.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'New categories: ${preview.newCategories.map((c) => c.name).join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (preview.projectedBalances.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Projected Final Balances',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            for (final b in preview.projectedBalances)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${b.accountName}${b.isNew ? ' (new)' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      '${CurrencyFormatter.format(b.projectedBalance, currency: b.currency)} '
                      '(${CurrencyFormatter.format(b.delta, currency: b.currency, showSign: true)})',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (preview.errors.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Rows skipped due to errors (showing first 10):',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.error,
                  ),
            ),
            for (final err in preview.errors.take(10))
              Text(
                'Row ${err.rowNumber}: ${err.message}',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.error),
              ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: busy || !preview.hasChanges ? null : onCommit,
            icon: const Icon(Icons.check_circle_outline),
            label: Text(
              preview.hasChanges
                  ? 'Confirm & Import ${preview.newTransactions.length} Records'
                  : 'Nothing New to Import',
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewChip extends StatelessWidget {
  const _PreviewChip({
    required this.label,
    required this.value,
    this.isError = false,
  });

  final String label;
  final String value;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isError ? scheme.errorContainer : scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isError ? scheme.error : scheme.outlineVariant,
        ),
      ),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isError ? scheme.onErrorContainer : scheme.onSurface,
              ),
          children: [
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
