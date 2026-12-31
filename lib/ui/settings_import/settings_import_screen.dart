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
              'Imported ${result.transactionsImported} records · '
              '${result.accountsCreated} new accounts · '
              '${result.categoriesCreated} new categories · '
              '${result.transfersPaired} transfers · '
              '${result.duplicatesSkipped} skipped';
        });
      }
      _showSnack('Import complete');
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
      final content =
          asJson ? await exporter.exportJson() : await exporter.exportCsv();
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
    final hPad = AppSpacing.pagePadding(MediaQuery.sizeOf(context).width);
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(hPad, AppSpacing.lg, hPad, 64),
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppSpacing.maxListWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 0. Appearance
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionHeader(
                          icon: Icons.palette_outlined,
                          title: 'Appearance',
                          subtitle: 'Display mode and accent color',
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        ThemeAppearanceControls(
                          settings: themeSettings,
                          onModeChanged: themeController.setMode,
                          onPaletteChanged: themeController.setPalette,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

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
                    _showSnack('Device ID copied');
                  },
                ),
                const SizedBox(height: AppSpacing.lg),

                // 2. Wallet Importer
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionHeader(
                          icon: Icons.upload_file_outlined,
                          title: 'Import',
                          subtitle: 'Wallet CSV or XLSX export',
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            FilledButton.icon(
                              onPressed: _busyImport
                                  ? null
                                  : _pickAndPreviewWalletFile,
                              icon: _busyImport
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.upload_file_outlined,
                                      size: 18,
                                    ),
                              label: const Text('Choose file'),
                            ),
                            if (_preview != null)
                              OutlinedButton(
                                onPressed: _busyImport
                                    ? null
                                    : () => setState(() => _preview = null),
                                child: const Text('Discard'),
                              ),
                          ],
                        ),
                        if (_statusMessage != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm + 2,
                            ),
                            decoration: BoxDecoration(
                              color: finance.incomeContainer,
                              borderRadius: BorderRadius.circular(AppRadii.md),
                              border: Border.all(
                                color: finance.income.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                  color: finance.income,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    _statusMessage!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurface,
                                          fontFeatures: kTabularFigures,
                                        ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Dismiss',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      setState(() => _statusMessage = null),
                                  icon: const Icon(
                                    Icons.close_outlined,
                                    size: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_preview != null) ...[
                          const SizedBox(height: AppSpacing.lg),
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
                const SizedBox(height: AppSpacing.lg),

                // 3. Local Backup Export
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionHeader(
                          icon: Icons.download_outlined,
                          title: 'Backup & export',
                          subtitle: 'Save transactions as CSV or full JSON',
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _busyExport
                                  ? null
                                  : () => _exportBackup(asJson: false),
                              icon: const Icon(
                                Icons.table_chart_outlined,
                                size: 17,
                              ),
                              label: const Text('Export CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busyExport
                                  ? null
                                  : () => _exportBackup(asJson: true),
                              icon: const Icon(
                                Icons.data_object_outlined,
                                size: 17,
                              ),
                              label: const Text('Export JSON'),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 19, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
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
    final finance = context.financeColors;
    final isConnected = syncState.auth.isSignedIn;
    final lastSyncedLabel = syncState.lastSyncedAtMs != null
        ? DateFormat('d MMM y, HH:mm').format(
            DateTime.fromMillisecondsSinceEpoch(
              syncState.lastSyncedAtMs!,
              isUtc: true,
            ).toLocal(),
          )
        : 'Never';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              icon: isConnected
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              title: 'Google Drive sync',
              subtitle: 'Syncs changes privately to your Drive',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isConnected ? finance.income : scheme.outline,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs + 2),
                  Text(
                    isConnected ? 'Connected' : 'Off',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: isConnected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            // Key-value metadata block
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                children: [
                  if (isConnected) ...[
                    _MetadataRow(
                      label: 'Name',
                      value: syncState.auth.displayName?.trim().isNotEmpty ==
                              true
                          ? syncState.auth.displayName!.trim()
                          : 'Not available',
                      selectable: true,
                    ),
                    Divider(height: 1, color: scheme.outlineVariant),
                    _MetadataRow(
                      label: 'Email',
                      value: syncState.auth.email?.trim().isNotEmpty == true
                          ? syncState.auth.email!.trim()
                          : 'Reconnect to grant email access',
                      selectable: true,
                    ),
                  ] else
                    const _MetadataRow(
                      label: 'Account',
                      value: 'Not connected',
                    ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  _MetadataRow(
                    label: 'Last sync',
                    value: lastSyncedLabel,
                    tabular: true,
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs + 2,
                      AppSpacing.xs,
                      AppSpacing.xs + 2,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 84,
                          child: Text(
                            'Device ID',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            deviceId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy ID',
                          visualDensity: VisualDensity.compact,
                          onPressed: onCopyDeviceId,
                          icon: const Icon(Icons.copy_outlined, size: 16),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (syncState.lastReport != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Last run: ${syncState.lastReport!.remoteDevicesChecked} device(s) · '
                '${syncState.lastReport!.eventsApplied} applied · '
                '${syncState.lastReport!.eventsSkipped} skipped',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontFeatures: kTabularFigures,
                    ),
              ),
            ],
            if (syncState.lastError != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: finance.expenseContainer,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(
                    color: scheme.error.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  syncState.lastError!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (syncState.isAuthenticating) ...[
                  FilledButton.icon(
                    onPressed: null,
                    icon: const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    ),
                    label: const Text('Waiting for sign-in…'),
                  ),
                  OutlinedButton(
                    onPressed: onCancelSignIn,
                    child: const Text('Cancel'),
                  ),
                ] else if (!isConnected)
                  FilledButton.icon(
                    onPressed: syncState.isSyncing ? null : onSignIn,
                    icon: const Icon(Icons.login_outlined, size: 17),
                    label: const Text('Connect Drive'),
                  )
                else ...[
                  FilledButton.icon(
                    onPressed: syncState.isSyncing ? null : onSyncNow,
                    icon: syncState.isSyncing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          )
                        : const Icon(Icons.sync_outlined, size: 17),
                    label: Text(syncState.isSyncing ? 'Syncing…' : 'Sync now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: syncState.isSyncing ? null : onSignOut,
                    icon: const Icon(Icons.logout_outlined, size: 17),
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

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.label,
    required this.value,
    this.tabular = false,
    this.selectable = false,
  });

  final String label;
  final String value;
  final bool tabular;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontFeatures: tabular ? kTabularFigures : null,
        );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(label, style: Theme.of(context).textTheme.labelSmall),
          ),
          Expanded(
            child: selectable
                ? SelectableText(value, style: textStyle)
                : Text(value, style: textStyle),
          ),
        ],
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
    final finance = context.financeColors;

    final stats = [
      (label: 'Rows', value: '${preview.totalRows}', isError: false),
      (
        label: 'To import',
        value: '${preview.newTransactions.length}',
        isError: false,
      ),
      (
        label: 'Skipped',
        value: '${preview.duplicatesSkipped}',
        isError: false,
      ),
      (
        label: 'Transfers',
        value: '${preview.transfersPaired}',
        isError: false,
      ),
      (
        label: 'New accts',
        value: '${preview.newAccounts.length}',
        isError: false,
      ),
      (
        label: 'New cats',
        value: '${preview.newCategories.length}',
        isError: false,
      ),
      if (preview.errors.isNotEmpty)
        (label: 'Errors', value: '${preview.errors.length}', isError: true),
    ];

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Preview · ${preview.sourceFileName}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xl,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final s in stats)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.label,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            s.value,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: s.isError
                                      ? scheme.error
                                      : scheme.onSurface,
                                  fontFeatures: kTabularFigures,
                                ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (preview.newAccounts.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Accounts: ${preview.newAccounts.map((a) => a.name).join(', ')}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
                if (preview.newCategories.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Categories: ${preview.newCategories.map((c) => c.name).join(', ')}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ],
            ),
          ),
          if (preview.projectedBalances.isNotEmpty) ...[
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      'Projected balance',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Delta',
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Final',
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            for (var i = 0; i < preview.projectedBalances.length; i++) ...[
              Builder(
                builder: (context) {
                  final b = preview.projectedBalances[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            '${b.accountName}${b.isNew ? ' (new)' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurface),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            CurrencyFormatter.format(
                              b.delta,
                              currency: b.currency,
                              showSign: true,
                            ),
                            textAlign: TextAlign.right,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: b.delta >= 0
                                          ? finance.income
                                          : finance.expense,
                                      fontFeatures: kTabularFigures,
                                    ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            CurrencyFormatter.format(
                              b.projectedBalance,
                              currency: b.currency,
                            ),
                            textAlign: TextAlign.right,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurface,
                                      fontFeatures: kTabularFigures,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              if (i < preview.projectedBalances.length - 1)
                Divider(height: 1, color: scheme.outlineVariant),
            ],
          ],
          if (preview.errors.isNotEmpty) ...[
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Skipped rows (first 10)',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.error,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final err in preview.errors.take(10))
                    Text(
                      'Row ${err.rowNumber}: ${err.message}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                ],
              ),
            ),
          ],
          Divider(height: 1, color: scheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: busy || !preview.hasChanges ? null : onCommit,
                icon: const Icon(Icons.check_outlined, size: 17),
                label: Text(
                  preview.hasChanges
                      ? 'Import ${preview.newTransactions.length} records'
                      : 'Nothing to import',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
