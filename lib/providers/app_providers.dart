import 'package:flutter/material.dart' show Brightness, ThemeMode, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device_id_service.dart';
import '../core/theme.dart';
import '../core/theme_preferences.dart';
import '../data/db/account_dao.dart';
import '../data/db/app_database.dart';
import '../data/db/category_dao.dart';
import '../data/db/delta_log_writer.dart';
import '../data/db/transaction_dao.dart';
import '../data/importer/backup_exporter.dart';
import '../data/importer/wallet_importer.dart';
import '../data/models/account.dart';
import '../data/models/category.dart';
import '../data/models/transaction_record.dart';
import '../data/sync/delta_sync_engine.dart';
import '../data/sync/drive_auth_service.dart';
import '../data/sync/drive_client.dart';

class AppServices {
  const AppServices({
    required this.deviceId,
    required this.database,
    required this.deltaLogWriter,
    required this.accountDao,
    required this.categoryDao,
    required this.transactionDao,
    required this.authService,
    required this.driveClient,
    required this.syncEngine,
    required this.importer,
    required this.exporter,
    required this.themePreferences,
    required this.initialThemeSettings,
  });

  final String deviceId;
  final AppDatabase database;
  final DeltaLogWriter deltaLogWriter;
  final AccountDao accountDao;
  final CategoryDao categoryDao;
  final TransactionDao transactionDao;
  final DriveAuthService authService;
  final GoogleDriveClient driveClient;
  final DeltaSyncEngine syncEngine;
  final WalletImporter importer;
  final BackupExporter exporter;
  final ThemePreferencesService themePreferences;
  final AppThemeSettings initialThemeSettings;
}

class ThemeSettingsController extends StateNotifier<AppThemeSettings> {
  ThemeSettingsController(this._service, AppThemeSettings initial)
      : super(initial);

  final ThemePreferencesService _service;

  Future<void> setMode(ThemeMode mode) async {
    final next = state.copyWith(mode: mode);
    state = next;
    await _service.save(next);
  }

  Future<void> setPalette(AppThemePalette palette) async {
    final next = state.copyWith(palette: palette);
    state = next;
    await _service.save(next);
  }

  Future<void> toggleDarkLight(Brightness currentBrightness) async {
    final nextMode =
        currentBrightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
    await setMode(nextMode);
  }
}

final themeSettingsProvider =
    StateNotifierProvider<ThemeSettingsController, AppThemeSettings>((ref) {
  final services = ref.watch(appServicesProvider);
  return ThemeSettingsController(
    services.themePreferences,
    services.initialThemeSettings,
  );
});

final appServicesProvider = Provider<AppServices>((ref) {
  throw UnimplementedError('appServicesProvider must be overridden in main()');
});

/// Bumped after any local write, import, or sync merge so all reactive queries refresh.
final dataRevisionProvider = StateProvider<int>((ref) => 0);

void bumpDataRevision(WidgetRef ref) {
  ref.read(dataRevisionProvider.notifier).state++;
}

final accountsWithBalancesProvider =
    FutureProvider<List<AccountWithBalance>>((ref) async {
  ref.watch(dataRevisionProvider);
  final services = ref.watch(appServicesProvider);
  return services.accountDao.getAccountsWithBalances();
});

final accountsProvider = FutureProvider<List<Account>>((ref) async {
  ref.watch(dataRevisionProvider);
  final services = ref.watch(appServicesProvider);
  return services.accountDao.getAll(includeDeleted: false);
});

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dataRevisionProvider);
  final services = ref.watch(appServicesProvider);
  return services.categoryDao.getAll(includeDeleted: false);
});

final allLabelsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(dataRevisionProvider);
  final services = ref.watch(appServicesProvider);
  return services.transactionDao.getAllLabels();
});

final totalNetWorthProvider = Provider<AsyncValue<double>>((ref) {
  return ref.watch(accountsWithBalancesProvider).whenData(
        (items) => items.fold<double>(0.0, (sum, item) => sum + item.balance),
      );
});

final transactionFilterProvider = StateProvider<TransactionFilter>(
  (ref) => const TransactionFilter(),
);

final filteredTransactionsProvider =
    FutureProvider<List<TransactionRecord>>((ref) async {
  ref.watch(dataRevisionProvider);
  final filter = ref.watch(transactionFilterProvider);
  final services = ref.watch(appServicesProvider);
  return services.transactionDao.queryFiltered(filter);
});

final currentMonthSummaryProvider = FutureProvider<PeriodSummary>((ref) async {
  ref.watch(dataRevisionProvider);
  final services = ref.watch(appServicesProvider);
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, 1).toUtc().millisecondsSinceEpoch;
  final end = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999)
      .toUtc()
      .millisecondsSinceEpoch;
  return services.transactionDao.getPeriodSummary(
    startDateMs: start,
    endDateMs: end,
  );
});

enum AnalyticsPeriod {
  thisMonth('This Month'),
  threeMonths('3 Months'),
  sixMonths('6 Months'),
  oneYear('1 Year'),
  allTime('All Time');

  const AnalyticsPeriod(this.label);
  final String label;

  ({int? startMs, int? endMs}) range() {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999)
        .toUtc()
        .millisecondsSinceEpoch;
    switch (this) {
      case AnalyticsPeriod.thisMonth:
        return (
          startMs:
              DateTime(now.year, now.month, 1).toUtc().millisecondsSinceEpoch,
          endMs: end,
        );
      case AnalyticsPeriod.threeMonths:
        return (
          startMs: DateTime(now.year, now.month - 2, 1)
              .toUtc()
              .millisecondsSinceEpoch,
          endMs: end,
        );
      case AnalyticsPeriod.sixMonths:
        return (
          startMs: DateTime(now.year, now.month - 5, 1)
              .toUtc()
              .millisecondsSinceEpoch,
          endMs: end,
        );
      case AnalyticsPeriod.oneYear:
        return (
          startMs: DateTime(now.year - 1, now.month + 1, 1)
              .toUtc()
              .millisecondsSinceEpoch,
          endMs: end,
        );
      case AnalyticsPeriod.allTime:
        return (startMs: null, endMs: null);
    }
  }
}

final analyticsPeriodProvider = StateProvider<AnalyticsPeriod>(
  (ref) => AnalyticsPeriod.sixMonths,
);

/// When non-null (first day of a month in local time), Analytics focuses strictly
/// on that single calendar month instead of the rolling [analyticsPeriodProvider].
final selectedAnalyticsMonthProvider = StateProvider<DateTime?>((ref) => null);

/// Effective UTC millisecond range shared by all Analytics providers.
final analyticsRangeProvider = Provider<({int? startMs, int? endMs})>((ref) {
  final selectedMonth = ref.watch(selectedAnalyticsMonthProvider);
  if (selectedMonth != null) {
    final start = DateTime(selectedMonth.year, selectedMonth.month, 1)
        .toUtc()
        .millisecondsSinceEpoch;
    final end = DateTime(
      selectedMonth.year,
      selectedMonth.month + 1,
      0,
      23,
      59,
      59,
      999,
    ).toUtc().millisecondsSinceEpoch;
    return (startMs: start, endMs: end);
  }
  return ref.watch(analyticsPeriodProvider).range();
});

/// 'expense' | 'income' toggle for the category drill-down chart.
final analyticsBreakdownTypeProvider = StateProvider<String>((ref) => 'expense');

/// When non-null, Analytics drills down into subcategories of this parent category.
final selectedAnalyticsParentProvider =
    StateProvider<({String id, String name, String? colorHex})?>((ref) => null);

/// When non-null (while drilled down), expands matching transactions under this subcategory.
final expandedAnalyticsSubcategoryIdProvider =
    StateProvider<String?>((ref) => null);

@immutable
class AnalyticsSnapshot {
  const AnalyticsSnapshot({
    required this.summary,
    required this.categoryBreakdown,
    required this.monthlyCashFlow,
    required this.balanceTrend,
  });

  final PeriodSummary summary;
  final List<CategorySpending> categoryBreakdown;
  final List<MonthlyCashFlow> monthlyCashFlow;
  final List<BalanceTrendPoint> balanceTrend;
}

final analyticsSnapshotProvider = FutureProvider<AnalyticsSnapshot>((ref) async {
  ref.watch(dataRevisionProvider);
  final period = ref.watch(analyticsPeriodProvider);
  final breakdownType = ref.watch(analyticsBreakdownTypeProvider);
  final services = ref.watch(appServicesProvider);
  final range = ref.watch(analyticsRangeProvider);
  final cashFlowRange = ref.watch(selectedAnalyticsMonthProvider) != null
      ? (period == AnalyticsPeriod.thisMonth
          ? AnalyticsPeriod.sixMonths.range()
          : period.range())
      : range;

  final results = await Future.wait([
    services.transactionDao.getPeriodSummary(
      startDateMs: range.startMs,
      endDateMs: range.endMs,
    ),
    services.transactionDao.getSpendingByParentCategory(
      startDateMs: range.startMs,
      endDateMs: range.endMs,
      type: breakdownType,
    ),
    services.transactionDao.getMonthlyCashFlow(
      startDateMs: cashFlowRange.startMs,
      endDateMs: cashFlowRange.endMs,
    ),
    services.transactionDao.getBalanceTrend(
      startDateMs: range.startMs,
      endDateMs: range.endMs,
    ),
  ]);

  return AnalyticsSnapshot(
    summary: results[0] as PeriodSummary,
    categoryBreakdown: results[1] as List<CategorySpending>,
    monthlyCashFlow: results[2] as List<MonthlyCashFlow>,
    balanceTrend: results[3] as List<BalanceTrendPoint>,
  );
});

final subcategoryDrilldownProvider =
    FutureProvider<List<CategorySpending>>((ref) async {
  ref.watch(dataRevisionProvider);
  final selectedParent = ref.watch(selectedAnalyticsParentProvider);
  if (selectedParent == null) return const [];
  final breakdownType = ref.watch(analyticsBreakdownTypeProvider);
  final services = ref.watch(appServicesProvider);
  final range = ref.watch(analyticsRangeProvider);

  return services.transactionDao.getSpendingBySubcategory(
    parentCategoryId: selectedParent.id,
    startDateMs: range.startMs,
    endDateMs: range.endMs,
    type: breakdownType,
  );
});

final subcategoryTransactionsProvider =
    FutureProvider.family<List<TransactionRecord>, String>(
  (ref, categoryId) async {
    ref.watch(dataRevisionProvider);
    final breakdownType = ref.watch(analyticsBreakdownTypeProvider);
    final services = ref.watch(appServicesProvider);
    final range = ref.watch(analyticsRangeProvider);

    return services.transactionDao.queryFiltered(
      TransactionFilter(
        categoryId: categoryId,
        type: breakdownType,
        startDateMs: range.startMs,
        endDateMs: range.endMs,
      ),
    );
  },
);

@immutable
class SyncUiState {
  const SyncUiState({
    required this.auth,
    this.isAuthenticating = false,
    this.isSyncing = false,
    this.lastSyncedAtMs,
    this.lastReport,
    this.lastError,
  });

  final DriveAuthState auth;
  final bool isAuthenticating;
  final bool isSyncing;
  final int? lastSyncedAtMs;
  final SyncReport? lastReport;
  final String? lastError;

  SyncUiState copyWith({
    DriveAuthState? auth,
    bool? isAuthenticating,
    bool? isSyncing,
    int? lastSyncedAtMs,
    SyncReport? lastReport,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncUiState(
      auth: auth ?? this.auth,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAtMs: lastSyncedAtMs ?? this.lastSyncedAtMs,
      lastReport: lastReport ?? this.lastReport,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class SyncController extends StateNotifier<SyncUiState> {
  SyncController(this._ref, this._services)
      : super(SyncUiState(auth: _services.authService.currentState)) {
    _init();
  }

  final Ref _ref;
  final AppServices _services;

  Future<void> _init() async {
    try {
      final lastSynced = await _services.syncEngine.getLastSyncedAt();
      final auth = await _services.authService.restoreSession();
      state = state.copyWith(
        auth: auth,
        lastSyncedAtMs: lastSynced,
        lastError: auth.lastError,
        clearError: auth.lastError == null,
      );
      if (auth.isSignedIn) {
        await syncNow(silentOnError: true);
      }
    } catch (e) {
      state = state.copyWith(
        isAuthenticating: false,
        isSyncing: false,
        lastError: 'Initialization failed: $e',
      );
    }
  }

  Future<void> signIn() async {
    if (state.isAuthenticating || state.isSyncing) return;
    state = state.copyWith(isAuthenticating: true, clearError: true);
    try {
      final auth = await _services.authService.signIn();
      state = state.copyWith(
        auth: auth,
        isAuthenticating: false,
        lastError: auth.isSignedIn ? null : auth.lastError,
        clearError: auth.isSignedIn,
      );
      if (auth.isSignedIn) {
        await syncNow();
      }
    } catch (e) {
      state = state.copyWith(
        isAuthenticating: false,
        lastError: 'Sign-in failed: $e',
      );
    }
  }

  Future<void> cancelSignIn() async {
    await _services.authService.cancelSignIn();
    state = state.copyWith(
      isAuthenticating: false,
      lastError: 'Sign-in cancelled.',
    );
  }

  Future<void> signOut() async {
    final auth = await _services.authService.signOut();
    state = state.copyWith(
      auth: auth,
      isAuthenticating: false,
      isSyncing: false,
      clearError: true,
    );
  }

  Future<SyncReport?> syncNow({bool silentOnError = false}) async {
    if (!state.auth.isSignedIn) {
      if (!silentOnError) {
        state = state.copyWith(
          lastError: 'Connect Google Drive in Settings before syncing.',
        );
      }
      return null;
    }
    if (state.isSyncing || state.isAuthenticating) return null;

    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final report = await _services.syncEngine.sync().timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw StateError(
              'Sync timed out after 30 seconds. Check your internet connection or reconnect Google Drive.',
            ),
          );
      state = state.copyWith(
        isSyncing: false,
        lastSyncedAtMs: report.syncedAtMs,
        lastReport: report,
        clearError: true,
      );
      _ref.read(dataRevisionProvider.notifier).state++;
      return report;
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: 'Sync failed: ${e.toString().replaceFirst('Bad state: ', '')}',
      );
      return null;
    }
  }
}

final syncControllerProvider =
    StateNotifierProvider<SyncController, SyncUiState>((ref) {
  final services = ref.watch(appServicesProvider);
  return SyncController(ref, services);
});

Future<AppServices> initializeAppServices() async {
  final deviceIdService = DeviceIdService();
  final deviceId = await deviceIdService.getOrCreateDeviceId();
  final database = await AppDatabase.open(deviceIdService: deviceIdService);
  final deltaLogWriter = DeltaLogWriter(
    fileProvider: () => deviceIdService.getLocalDeltaLogFile(deviceId: deviceId),
  );
  final accountDao = AccountDao(database: database, deltaLog: deltaLogWriter);
  final categoryDao = CategoryDao(database: database, deltaLog: deltaLogWriter);
  final transactionDao =
      TransactionDao(database: database, deltaLog: deltaLogWriter);

  // One-time safe migration: segregate flat Wallet categories into
  // parent category -> subcategory hierarchy without modifying transactions.
  try {
    await categoryDao.organizeIntoWalletHierarchy();
  } catch (_) {
    // Non-fatal; user can also trigger this manually from Accounts & Categories.
  }
  final authService = DriveAuthService();
  final driveClient = GoogleDriveClient(authService);
  final syncEngine = DeltaSyncEngine(
    database: database,
    localDeltaLog: deltaLogWriter,
    driveClient: driveClient,
    myDeviceId: deviceId,
  );
  final importer = WalletImporter(
    database: database,
    deltaLog: deltaLogWriter,
    accountDao: accountDao,
    categoryDao: categoryDao,
    transactionDao: transactionDao,
  );
  final exporter = BackupExporter(
    accountDao: accountDao,
    categoryDao: categoryDao,
    transactionDao: transactionDao,
    deviceId: deviceId,
  );
  final themePreferences =
      ThemePreferencesService(deviceIdService: deviceIdService);
  final initialThemeSettings = await themePreferences.load();

  return AppServices(
    deviceId: deviceId,
    database: database,
    deltaLogWriter: deltaLogWriter,
    accountDao: accountDao,
    categoryDao: categoryDao,
    transactionDao: transactionDao,
    authService: authService,
    driveClient: driveClient,
    syncEngine: syncEngine,
    importer: importer,
    exporter: exporter,
    themePreferences: themePreferences,
    initialThemeSettings: initialThemeSettings,
  );
}
