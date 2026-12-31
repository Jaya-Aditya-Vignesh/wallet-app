import 'package:flutter/foundation.dart';

@immutable
class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    this.currency = 'INR',
    this.initialBalance = 0.0,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String id;
  final String name;
  final String type;
  final String currency;
  final double initialBalance;
  final int updatedAt;
  final bool isDeleted;

  Account copyWith({
    String? id,
    String? name,
    String? type,
    String? currency,
    double? initialBalance,
    int? updatedAt,
    bool? isDeleted,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      currency: currency ?? this.currency,
      initialBalance: initialBalance ?? this.initialBalance,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'type': type,
        'currency': currency,
        'initial_balance': initialBalance,
        'updated_at': updatedAt,
        'is_deleted': isDeleted ? 1 : 0,
      };

  factory Account.fromMap(Map<String, dynamic> map) => Account(
        id: map['id'] as String,
        name: map['name'] as String,
        type: map['type'] as String,
        currency: (map['currency'] as String?) ?? 'INR',
        initialBalance: (map['initial_balance'] as num?)?.toDouble() ?? 0.0,
        updatedAt: (map['updated_at'] as num).toInt(),
        isDeleted: ((map['is_deleted'] as num?)?.toInt() ?? 0) != 0,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Account &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          type == other.type &&
          currency == other.currency &&
          initialBalance == other.initialBalance &&
          updatedAt == other.updatedAt &&
          isDeleted == other.isDeleted;

  @override
  int get hashCode =>
      Object.hash(id, name, type, currency, initialBalance, updatedAt, isDeleted);
}

@immutable
class AccountWithBalance {
  const AccountWithBalance({
    required this.account,
    required this.balance,
  });

  final Account account;
  final double balance;
}
