import 'package:flutter/material.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'Wallet Local';
  static const String databaseName = 'wallet_clone.db';
  static const int databaseVersion = 1;
  static const String deviceIdFileName = 'device_id.txt';
  static const String deltaDirectoryName = 'delta';
  static const String deltaFilePrefix = 'changes_';
  static const String deltaFileSuffix = '.jsonl';

  /// Strict Google Drive scope limiting access exclusively to appDataFolder.
  static const String driveAppDataScope =
      'https://www.googleapis.com/auth/drive.appdata';

  /// Windows Desktop OAuth client credentials injected at build/run time.
  /// Pass via:
  /// --dart-define=GOOGLE_WINDOWS_CLIENT_ID=...
  /// --dart-define=GOOGLE_WINDOWS_CLIENT_SECRET=...
  static const String windowsClientId = String.fromEnvironment(
    'GOOGLE_WINDOWS_CLIENT_ID',
    defaultValue: '',
  );
  static const String windowsClientSecret = String.fromEnvironment(
    'GOOGLE_WINDOWS_CLIENT_SECRET',
    defaultValue: '',
  );

  static const String defaultCurrency = 'INR';

  /// Responsive breakpoint switching NavigationBar (mobile) -> NavigationRail (desktop).
  static const double desktopBreakpoint = 840.0;

  static const List<String> supportedCurrencies = [
    'INR',
    'USD',
    'EUR',
    'GBP',
    'AED',
    'SGD',
    'JPY',
    'AUD',
    'CAD',
  ];

  static const Map<String, String> currencySymbols = {
    'INR': '₹',
    'USD': '\$',
    'EUR': '€',
    'GBP': '£',
    'AED': 'د.إ',
    'SGD': 'S\$',
    'JPY': '¥',
    'AUD': 'A\$',
    'CAD': 'C\$',
  };

  static const List<String> accountTypes = [
    'cash',
    'bank',
    'credit_card',
    'savings',
    'investment',
    'wallet',
    'loan',
    'other',
  ];

  static const Map<String, String> accountTypeLabels = {
    'cash': 'Cash',
    'bank': 'Bank Account',
    'credit_card': 'Credit Card',
    'savings': 'Savings',
    'investment': 'Investment',
    'wallet': 'Digital Wallet',
    'loan': 'Loan',
    'other': 'Other',
  };

  static const Map<String, IconData> accountTypeIcons = {
    'cash': Icons.payments_outlined,
    'bank': Icons.account_balance_outlined,
    'credit_card': Icons.credit_card_outlined,
    'savings': Icons.savings_outlined,
    'investment': Icons.trending_up_outlined,
    'wallet': Icons.account_balance_wallet_outlined,
    'loan': Icons.receipt_long_outlined,
    'other': Icons.wallet_outlined,
  };

  static const List<String> paymentTypes = [
    'Cash',
    'UPI',
    'Debit Card',
    'Credit Card',
    'Bank Transfer',
    'Net Banking',
    'Voucher',
    'Other',
  ];

  static const List<String> categoryColorHexPalette = [
    '#0F766E',
    '#2563EB',
    '#7C3AED',
    '#DB2777',
    '#DC2626',
    '#EA580C',
    '#D97706',
    '#65A30D',
    '#0891B2',
    '#4F46E5',
    '#64748B',
    '#059669',
  ];

  static const Map<String, IconData> categoryIcons = {
    'food': Icons.restaurant_outlined,
    'groceries': Icons.shopping_cart_outlined,
    'transport': Icons.directions_car_outlined,
    'fuel': Icons.local_gas_station_outlined,
    'shopping': Icons.shopping_bag_outlined,
    'bills': Icons.receipt_outlined,
    'utilities': Icons.bolt_outlined,
    'housing': Icons.home_outlined,
    'health': Icons.medical_services_outlined,
    'entertainment': Icons.movie_outlined,
    'travel': Icons.flight_outlined,
    'education': Icons.school_outlined,
    'fitness': Icons.fitness_center_outlined,
    'subscriptions': Icons.subscriptions_outlined,
    'salary': Icons.work_outline,
    'business': Icons.storefront_outlined,
    'investment': Icons.trending_up_outlined,
    'gift': Icons.card_giftcard_outlined,
    'refund': Icons.replay_outlined,
    'other': Icons.category_outlined,
  };

  static String deltaFileNameForDevice(String deviceId) =>
      '$deltaFilePrefix$deviceId$deltaFileSuffix';

  static String? extractDeviceIdFromDeltaFileName(String fileName) {
    if (!fileName.startsWith(deltaFilePrefix) ||
        !fileName.endsWith(deltaFileSuffix)) {
      return null;
    }
    final id = fileName.substring(
      deltaFilePrefix.length,
      fileName.length - deltaFileSuffix.length,
    );
    return id.isEmpty ? null : id;
  }

  static Color parseColorHex(String? hex, {Color fallback = const Color(0xFF0F766E)}) {
    if (hex == null || hex.trim().isEmpty) return fallback;
    var cleaned = hex.trim().replaceFirst('#', '');
    if (cleaned.length == 6) cleaned = 'FF$cleaned';
    if (cleaned.length != 8) return fallback;
    final parsed = int.tryParse(cleaned, radix: 16);
    return parsed == null ? fallback : Color(parsed);
  }

  static IconData iconForKey(String? key) {
    if (key == null || key.isEmpty) return Icons.category_outlined;
    return categoryIcons[key.toLowerCase()] ?? Icons.category_outlined;
  }

  static String suggestCategoryIconKey(String categoryName, String type) {
    final lower = categoryName.toLowerCase();
    if (lower.contains('food') ||
        lower.contains('dining') ||
        lower.contains('restaurant') ||
        lower.contains('coffee')) {
      return 'food';
    }
    if (lower.contains('grocer') || lower.contains('market')) return 'groceries';
    if (lower.contains('fuel') || lower.contains('petrol')) return 'fuel';
    if (lower.contains('transport') ||
        lower.contains('taxi') ||
        lower.contains('uber') ||
        lower.contains('auto') ||
        lower.contains('metro')) {
      return 'transport';
    }
    if (lower.contains('shop') || lower.contains('cloth')) return 'shopping';
    if (lower.contains('rent') || lower.contains('home') || lower.contains('house')) {
      return 'housing';
    }
    if (lower.contains('bill') || lower.contains('recharge')) return 'bills';
    if (lower.contains('utilit') || lower.contains('electric') || lower.contains('water')) {
      return 'utilities';
    }
    if (lower.contains('health') || lower.contains('medic') || lower.contains('pharm')) {
      return 'health';
    }
    if (lower.contains('movie') || lower.contains('entertain')) return 'entertainment';
    if (lower.contains('travel') || lower.contains('flight') || lower.contains('hotel')) {
      return 'travel';
    }
    if (lower.contains('educat') || lower.contains('book') || lower.contains('course')) {
      return 'education';
    }
    if (lower.contains('gym') || lower.contains('fit')) return 'fitness';
    if (lower.contains('subscri')) return 'subscriptions';
    if (lower.contains('salary') || lower.contains('wage') || lower.contains('income')) {
      return 'salary';
    }
    if (lower.contains('invest') || lower.contains('dividend') || lower.contains('interest')) {
      return 'investment';
    }
    if (lower.contains('gift')) return 'gift';
    if (lower.contains('refund') || lower.contains('cashback')) return 'refund';
    return type == 'income' ? 'salary' : 'other';
  }
}
