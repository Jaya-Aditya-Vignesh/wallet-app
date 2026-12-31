import 'package:flutter/foundation.dart' show immutable;

@immutable
class WalletCategoryGroupDef {
  const WalletCategoryGroupDef({
    required this.name,
    required this.type, // 'expense' | 'income'
    required this.colorHex,
    required this.iconKey,
    required this.subcategories,
    this.parentAliases = const [],
  });

  final String name;
  final String type;
  final String colorHex;
  final String iconKey;
  final List<String> subcategories;
  final List<String> parentAliases;
}

/// Official Wallet by BudgetBakers category group (`cat_group_*`) and
/// subcategory (`cat_sub_group_*`) hierarchy extracted from the exported
/// Wallet `strings-wallet` JSON dictionary.
class WalletCategoryTaxonomy {
  WalletCategoryTaxonomy._();

  static const List<WalletCategoryGroupDef> groups = [
    // ---- EXPENSE GROUPS ----
    WalletCategoryGroupDef(
      name: 'Food & Drinks',
      type: 'expense',
      colorHex: '#DC2626',
      iconKey: 'food',
      parentAliases: ['food', 'food & drink', 'food and drinks', 'food and drink', 'drinks'],
      subcategories: [
        'Groceries',
        'Restaurant, fast-food',
        'Bar, cafe',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Shopping',
      type: 'expense',
      colorHex: '#DB2777',
      iconKey: 'shopping',
      parentAliases: ['shop', 'shopping'],
      subcategories: [
        'Clothes & Footwear',
        'Jewels, accessories',
        'Health and beauty',
        'Kids',
        'Home, garden',
        'Pets, animals',
        'Electronics, accessories',
        'Gifts, joy',
        'Stationery, tools',
        'Drug-store, chemist',
        'Leisure time',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Housing',
      type: 'expense',
      colorHex: '#EA580C',
      iconKey: 'housing',
      parentAliases: ['home', 'house', 'housing'],
      subcategories: [
        'Rent',
        'Mortgage',
        'Energy, utilities',
        'Services',
        'Maintenance, repairs',
        'Property insurance',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Transportation',
      type: 'expense',
      colorHex: '#2563EB',
      iconKey: 'transport',
      parentAliases: ['transport', 'transportation', 'commute'],
      subcategories: [
        'Public transport',
        'Taxi',
        'Long distance',
        'Business trips',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Vehicle',
      type: 'expense',
      colorHex: '#0891B2',
      iconKey: 'fuel',
      parentAliases: ['vehicle', 'vehicles', 'car', 'bike', 'auto'],
      subcategories: [
        'Fuel',
        'Parking',
        'Vehicle maintenance',
        'Rentals',
        'Vehicle insurance',
        'Leasing',
        'Fines',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Life & Entertainment',
      type: 'expense',
      colorHex: '#7C3AED',
      iconKey: 'entertainment',
      parentAliases: ['life & entertainment', 'entertainment', 'lifestyle'],
      subcategories: [
        'Health care, doctor',
        'Wellness, beauty',
        'Active sport, fitness',
        'Culture, sport events',
        'Life events',
        'Hobbies',
        'Education, development',
        'Books, audio, subscriptions',
        'TV, Streaming',
        'Holiday, trips, hotels',
        'Charity, gifts',
        'Alcohol, tobacco',
        'Lottery, gambling',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Communication, PC',
      type: 'expense',
      colorHex: '#4F46E5',
      iconKey: 'subscriptions',
      parentAliases: ['communication, pc', 'communication', 'pc', 'tech'],
      subcategories: [
        'Telephony, mobile phone',
        'Internet',
        'Software, apps, games',
        'Postal services',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Financial expenses',
      type: 'expense',
      colorHex: '#64748B',
      iconKey: 'bills',
      parentAliases: ['financial expenses', 'finance', 'financial'],
      subcategories: [
        'Taxes',
        'Insurances',
        'Loans, interests',
        'Advisory',
        'Charges, Fees',
        'Child Support',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Investments',
      type: 'expense',
      colorHex: '#059669',
      iconKey: 'investment',
      parentAliases: ['investment', 'investments'],
      subcategories: [
        'Realty',
        'Vehicles, chattels',
        'Financial investments',
        'Savings',
        'Collections',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Others',
      type: 'expense',
      colorHex: '#64748B',
      iconKey: 'other',
      parentAliases: ['other', 'others', 'misc', 'miscellaneous', 'unknown expense'],
      subcategories: [
        'Others',
        'Missing',
        'Corrections',
      ],
    ),

    // ---- INCOME GROUPS ----
    WalletCategoryGroupDef(
      name: 'Income',
      type: 'income',
      colorHex: '#059669',
      iconKey: 'salary',
      parentAliases: ['income', 'earnings'],
      subcategories: [
        'Wage, invoices',
        'Rental income',
        'Dues & grants',
        'Lending, renting',
        'Checks, coupons',
        'Refunds (tax, purchase)',
        'Interests, dividends',
        'Sale',
        'Gifts',
      ],
    ),
    WalletCategoryGroupDef(
      name: 'Others',
      type: 'income',
      colorHex: '#64748B',
      iconKey: 'other',
      parentAliases: ['other', 'others', 'unknown income'],
      subcategories: [
        'Others',
      ],
    ),
  ];

  /// Fuzzy aliases mapping short/alternate exported category names to their
  /// parent group name (format: `normalized_alias|type` -> `WalletCategoryGroupDef`).
  static final Map<String, WalletCategoryGroupDef> _subToGroup = _buildSubMap();
  static final Map<String, WalletCategoryGroupDef> _parentNameToGroup =
      _buildParentMap();

  static String _norm(String value) => value
      .toLowerCase()
      .replaceAll('&', 'and')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  static Map<String, WalletCategoryGroupDef> _buildParentMap() {
    final map = <String, WalletCategoryGroupDef>{};
    for (final g in groups) {
      map['${_norm(g.name)}|${g.type}'] = g;
      for (final alias in g.parentAliases) {
        map['${_norm(alias)}|${g.type}'] = g;
      }
    }
    return map;
  }

  static Map<String, WalletCategoryGroupDef> _buildSubMap() {
    final map = <String, WalletCategoryGroupDef>{};
    for (final g in groups) {
      for (final sub in g.subcategories) {
        map['${_norm(sub)}|${g.type}'] = g;
      }
    }

    WalletCategoryGroupDef findGroup(String name, String type) =>
        groups.firstWhere((g) => g.name == name && g.type == type);

    // Extra common aliases from Wallet exports / CSV exports.
    final extras = <String, (String, String)>{
      // Food & Drinks
      'grocery|expense': ('Food & Drinks', 'expense'),
      'groceries|expense': ('Food & Drinks', 'expense'),
      'restaurant|expense': ('Food & Drinks', 'expense'),
      'restaurants|expense': ('Food & Drinks', 'expense'),
      'fast food|expense': ('Food & Drinks', 'expense'),
      'dining|expense': ('Food & Drinks', 'expense'),
      'bar|expense': ('Food & Drinks', 'expense'),
      'cafe|expense': ('Food & Drinks', 'expense'),
      'coffee|expense': ('Food & Drinks', 'expense'),
      'tea|expense': ('Food & Drinks', 'expense'),
      // Shopping
      'clothes|expense': ('Shopping', 'expense'),
      'clothes and shoes|expense': ('Shopping', 'expense'),
      'footwear|expense': ('Shopping', 'expense'),
      'shoes|expense': ('Shopping', 'expense'),
      'jewels|expense': ('Shopping', 'expense'),
      'accessories|expense': ('Shopping', 'expense'),
      'beauty|expense': ('Shopping', 'expense'),
      'health and beauty|expense': ('Shopping', 'expense'),
      'electronics|expense': ('Shopping', 'expense'),
      'drug store|expense': ('Shopping', 'expense'),
      'drugstore|expense': ('Shopping', 'expense'),
      'chemist|expense': ('Shopping', 'expense'),
      'pharmacy|expense': ('Shopping', 'expense'),
      'pets|expense': ('Shopping', 'expense'),
      'garden|expense': ('Shopping', 'expense'),
      'home and garden|expense': ('Shopping', 'expense'),
      'stationery|expense': ('Shopping', 'expense'),
      'tools|expense': ('Shopping', 'expense'),
      'gifts|expense': ('Shopping', 'expense'),
      'gift|expense': ('Shopping', 'expense'),
      'free time|expense': ('Shopping', 'expense'),
      // Housing
      'rent|expense': ('Housing', 'expense'),
      'mortgage|expense': ('Housing', 'expense'),
      'utilities|expense': ('Housing', 'expense'),
      'energy|expense': ('Housing', 'expense'),
      'electricity|expense': ('Housing', 'expense'),
      'water|expense': ('Housing', 'expense'),
      'maintenance|expense': ('Housing', 'expense'),
      'repairs|expense': ('Housing', 'expense'),
      'services|expense': ('Housing', 'expense'),
      'property insurance|expense': ('Housing', 'expense'),
      // Transportation
      'public transport|expense': ('Transportation', 'expense'),
      'taxi|expense': ('Transportation', 'expense'),
      'cab|expense': ('Transportation', 'expense'),
      'uber|expense': ('Transportation', 'expense'),
      'metro|expense': ('Transportation', 'expense'),
      'bus|expense': ('Transportation', 'expense'),
      'train|expense': ('Transportation', 'expense'),
      'flight|expense': ('Transportation', 'expense'),
      'long distance|expense': ('Transportation', 'expense'),
      'business trips|expense': ('Transportation', 'expense'),
      // Vehicle
      'fuel|expense': ('Vehicle', 'expense'),
      'petrol|expense': ('Vehicle', 'expense'),
      'gas|expense': ('Vehicle', 'expense'),
      'diesel|expense': ('Vehicle', 'expense'),
      'parking|expense': ('Vehicle', 'expense'),
      'vehicle maintenance|expense': ('Vehicle', 'expense'),
      'vehicle insurance|expense': ('Vehicle', 'expense'),
      'car maintenance|expense': ('Vehicle', 'expense'),
      'rentals|expense': ('Vehicle', 'expense'),
      'fines|expense': ('Vehicle', 'expense'),
      'leasing|expense': ('Vehicle', 'expense'),
      // Life & Entertainment
      'health care|expense': ('Life & Entertainment', 'expense'),
      'doctor|expense': ('Life & Entertainment', 'expense'),
      'medical|expense': ('Life & Entertainment', 'expense'),
      'wellness|expense': ('Life & Entertainment', 'expense'),
      'sport|expense': ('Life & Entertainment', 'expense'),
      'sports|expense': ('Life & Entertainment', 'expense'),
      'fitness|expense': ('Life & Entertainment', 'expense'),
      'gym|expense': ('Life & Entertainment', 'expense'),
      'active sport|expense': ('Life & Entertainment', 'expense'),
      'culture|expense': ('Life & Entertainment', 'expense'),
      'movies|expense': ('Life & Entertainment', 'expense'),
      'movie|expense': ('Life & Entertainment', 'expense'),
      'hobbies|expense': ('Life & Entertainment', 'expense'),
      'hobby|expense': ('Life & Entertainment', 'expense'),
      'education|expense': ('Life & Entertainment', 'expense'),
      'books|expense': ('Life & Entertainment', 'expense'),
      'subscriptions|expense': ('Life & Entertainment', 'expense'),
      'subscription|expense': ('Life & Entertainment', 'expense'),
      'streaming|expense': ('Life & Entertainment', 'expense'),
      'tv|expense': ('Life & Entertainment', 'expense'),
      'holiday|expense': ('Life & Entertainment', 'expense'),
      'travel|expense': ('Life & Entertainment', 'expense'),
      'trips|expense': ('Life & Entertainment', 'expense'),
      'hotels|expense': ('Life & Entertainment', 'expense'),
      'charity|expense': ('Life & Entertainment', 'expense'),
      'alcohol|expense': ('Life & Entertainment', 'expense'),
      'tobacco|expense': ('Life & Entertainment', 'expense'),
      'lottery|expense': ('Life & Entertainment', 'expense'),
      'gambling|expense': ('Life & Entertainment', 'expense'),
      'life events|expense': ('Life & Entertainment', 'expense'),
      // Communication, PC
      'telephony|expense': ('Communication, PC', 'expense'),
      'mobile|expense': ('Communication, PC', 'expense'),
      'mobile phone|expense': ('Communication, PC', 'expense'),
      'phone|expense': ('Communication, PC', 'expense'),
      'recharge|expense': ('Communication, PC', 'expense'),
      'internet|expense': ('Communication, PC', 'expense'),
      'wifi|expense': ('Communication, PC', 'expense'),
      'broadband|expense': ('Communication, PC', 'expense'),
      'software|expense': ('Communication, PC', 'expense'),
      'apps|expense': ('Communication, PC', 'expense'),
      'games|expense': ('Communication, PC', 'expense'),
      'postal|expense': ('Communication, PC', 'expense'),
      // Financial expenses
      'tax|expense': ('Financial expenses', 'expense'),
      'taxes|expense': ('Financial expenses', 'expense'),
      'insurance|expense': ('Financial expenses', 'expense'),
      'insurances|expense': ('Financial expenses', 'expense'),
      'loan|expense': ('Financial expenses', 'expense'),
      'loans|expense': ('Financial expenses', 'expense'),
      'interest|expense': ('Financial expenses', 'expense'),
      'interests|expense': ('Financial expenses', 'expense'),
      'emi|expense': ('Financial expenses', 'expense'),
      'charges|expense': ('Financial expenses', 'expense'),
      'fees|expense': ('Financial expenses', 'expense'),
      'bank fee|expense': ('Financial expenses', 'expense'),
      'advisory|expense': ('Financial expenses', 'expense'),
      'child support|expense': ('Financial expenses', 'expense'),
      'aliments|expense': ('Financial expenses', 'expense'),
      // Investments
      'stocks|expense': ('Investments', 'expense'),
      'mutual fund|expense': ('Investments', 'expense'),
      'sip|expense': ('Investments', 'expense'),
      'savings|expense': ('Investments', 'expense'),
      'realty|expense': ('Investments', 'expense'),
      'collections|expense': ('Investments', 'expense'),
      // Others
      'missing|expense': ('Others', 'expense'),
      'corrections|expense': ('Others', 'expense'),
      // Income
      'salary|income': ('Income', 'income'),
      'wage|income': ('Income', 'income'),
      'wages|income': ('Income', 'income'),
      'invoices|income': ('Income', 'income'),
      'bonus|income': ('Income', 'income'),
      'rental income|income': ('Income', 'income'),
      'dues|income': ('Income', 'income'),
      'grants|income': ('Income', 'income'),
      'lending|income': ('Income', 'income'),
      'renting|income': ('Income', 'income'),
      'checks|income': ('Income', 'income'),
      'coupons|income': ('Income', 'income'),
      'refund|income': ('Income', 'income'),
      'refunds|income': ('Income', 'income'),
      'cashback|income': ('Income', 'income'),
      'dividends|income': ('Income', 'income'),
      'interest|income': ('Income', 'income'),
      'interests|income': ('Income', 'income'),
      'sale|income': ('Income', 'income'),
      'gift|income': ('Income', 'income'),
      'gifts|income': ('Income', 'income'),
    };

    for (final entry in extras.entries) {
      map.putIfAbsent(entry.key, () => findGroup(entry.value.$1, entry.value.$2));
    }
    return map;
  }

  /// Returns true if [name] matches a top-level Wallet category group name.
  static WalletCategoryGroupDef? matchParentGroup(String name, String type) {
    final normalized = _norm(name);
    final exact = _parentNameToGroup['$normalized|$type'];
    if (exact != null) return exact;
    return null;
  }

  /// Resolves the parent Wallet group for a subcategory name (or returns null
  /// if it is already a top-level group name or custom unrecognized category).
  static WalletCategoryGroupDef? parentGroupForSubcategory(
    String categoryName,
    String type,
  ) {
    final normalized = _norm(categoryName);
    if (normalized.isEmpty) return null;

    // Exact match to subcategory first (handles e.g. 'Others' staying inside Others group
    // only when explicitly checked by caller).
    final subMatch = _subToGroup['$normalized|$type'];
    if (subMatch != null) {
      // Avoid nesting a category directly under itself when names match identically.
      if (_norm(subMatch.name) == normalized) return null;
      return subMatch;
    }

    // Don't nest a top-level group name under anything else.
    if (_parentNameToGroup.containsKey('$normalized|$type')) return null;

    // Gentle keyword fallback for compound custom names from Wallet exports.
    if (type == 'expense') {
      if (normalized.contains('grocer') ||
          normalized.contains('restaurant') ||
          normalized.contains('fast food') ||
          normalized.contains('cafe') ||
          normalized.contains('coffee')) {
        return groups.firstWhere((g) => g.name == 'Food & Drinks');
      }
      if (normalized.contains('clothes') ||
          normalized.contains('footwear') ||
          normalized.contains('electronics') ||
          normalized.contains('jewel') ||
          normalized.contains('drugstore') ||
          normalized.contains('chemist')) {
        return groups.firstWhere((g) => g.name == 'Shopping');
      }
      if (normalized.contains('fuel') ||
          normalized.contains('petrol') ||
          normalized.contains('parking') ||
          normalized.contains('vehicle')) {
        return groups.firstWhere((g) => g.name == 'Vehicle');
      }
      if (normalized.contains('taxi') ||
          normalized.contains('public transport') ||
          normalized.contains('uber') ||
          normalized.contains('metro')) {
        return groups.firstWhere((g) => g.name == 'Transportation');
      }
      if (normalized.contains('rent') ||
          normalized.contains('mortgage') ||
          normalized.contains('utilities') ||
          normalized.contains('electric') ||
          normalized.contains('maintenance')) {
        return groups.firstWhere((g) => g.name == 'Housing');
      }
      if (normalized.contains('internet') ||
          normalized.contains('mobile') ||
          normalized.contains('telephon') ||
          normalized.contains('software') ||
          normalized.contains('postal')) {
        return groups.firstWhere((g) => g.name == 'Communication, PC');
      }
      if (normalized.contains('doctor') ||
          normalized.contains('health care') ||
          normalized.contains('wellness') ||
          normalized.contains('sport') ||
          normalized.contains('fitness') ||
          normalized.contains('streaming') ||
          normalized.contains('holiday') ||
          normalized.contains('charity') ||
          normalized.contains('education') ||
          normalized.contains('alcohol') ||
          normalized.contains('lottery') ||
          normalized.contains('hobbies')) {
        return groups.firstWhere((g) => g.name == 'Life & Entertainment');
      }
      if (normalized.contains('tax') ||
          normalized.contains('insurance') ||
          normalized.contains('loan') ||
          normalized.contains('charge') ||
          normalized.contains('advisory')) {
        return groups.firstWhere((g) => g.name == 'Financial expenses');
      }
      if (normalized.contains('invest') ||
          normalized.contains('realty') ||
          normalized.contains('chattel') ||
          normalized.contains('saving')) {
        return groups.firstWhere((g) => g.name == 'Investments');
      }
    } else if (type == 'income') {
      if (normalized.contains('wage') ||
          normalized.contains('salary') ||
          normalized.contains('invoice') ||
          normalized.contains('rental') ||
          normalized.contains('refund') ||
          normalized.contains('dividend') ||
          normalized.contains('grant') ||
          normalized.contains('coupon') ||
          normalized.contains('lending') ||
          normalized.contains('gift') ||
          normalized.contains('sale')) {
        return groups.firstWhere((g) => g.name == 'Income' && g.type == 'income');
      }
    }
    return null;
  }
}
