import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class TransactionRecord {
  const TransactionRecord({
    required this.id,
    this.externalId,
    required this.accountId,
    this.categoryId,
    required this.amount,
    required this.type,
    this.paymentType,
    this.payee,
    this.note,
    this.labels,
    required this.date,
    this.transferPairId,
    required this.updatedAt,
    this.isDeleted = false,
  }) : assert(amount >= 0, 'Transaction amount must be stored as non-negative');

  final String id;
  final String? externalId;
  final String accountId;
  final String? categoryId;
  final double amount; // Always positive; `type` determines sign.
  final String type; // expense | income | transfer_out | transfer_in
  final String? paymentType;
  final String? payee;
  final String? note;
  final String? labels; // JSON array string (e.g., '["tag1","tag2"]') or null.
  final int date; // UTC epoch ms
  final String? transferPairId;
  final int updatedAt; // UTC epoch ms
  final bool isDeleted;

  bool get isExpense => type == 'expense';
  bool get isIncome => type == 'income';
  bool get isTransferOut => type == 'transfer_out';
  bool get isTransferIn => type == 'transfer_in';
  bool get isTransfer => isTransferOut || isTransferIn;

  double get signedAmount => (isIncome || isTransferIn) ? amount : -amount;

  DateTime get dateTimeUtc => DateTime.fromMillisecondsSinceEpoch(date, isUtc: true);
  DateTime get dateTimeLocal => dateTimeUtc.toLocal();

  List<String> get labelList => decodeLabels(labels);

  static List<String> decodeLabels(String? encoded) {
    if (encoded == null || encoded.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is List) {
        return decoded
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {
      return encoded
          .split(RegExp(r'[,;]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  static String? encodeLabels(List<String>? tags) {
    if (tags == null) return null;
    final cleaned = <String>[];
    final seen = <String>{};
    for (final raw in tags) {
      final tag = raw.trim();
      if (tag.isEmpty) continue;
      if (seen.add(tag.toLowerCase())) {
        cleaned.add(tag);
      }
    }
    if (cleaned.isEmpty) return null;
    return jsonEncode(cleaned);
  }

  TransactionRecord copyWith({
    String? id,
    String? externalId,
    bool clearExternalId = false,
    String? accountId,
    String? categoryId,
    bool clearCategoryId = false,
    double? amount,
    String? type,
    String? paymentType,
    bool clearPaymentType = false,
    String? payee,
    bool clearPayee = false,
    String? note,
    bool clearNote = false,
    String? labels,
    bool clearLabels = false,
    int? date,
    String? transferPairId,
    bool clearTransferPairId = false,
    int? updatedAt,
    bool? isDeleted,
  }) {
    return TransactionRecord(
      id: id ?? this.id,
      externalId: clearExternalId ? null : (externalId ?? this.externalId),
      accountId: accountId ?? this.accountId,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      amount: amount ?? this.amount,
      type: type ?? this.type,
      paymentType: clearPaymentType ? null : (paymentType ?? this.paymentType),
      payee: clearPayee ? null : (payee ?? this.payee),
      note: clearNote ? null : (note ?? this.note),
      labels: clearLabels ? null : (labels ?? this.labels),
      date: date ?? this.date,
      transferPairId:
          clearTransferPairId ? null : (transferPairId ?? this.transferPairId),
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'external_id': externalId,
        'account_id': accountId,
        'category_id': categoryId,
        'amount': amount,
        'type': type,
        'payment_type': paymentType,
        'payee': payee,
        'note': note,
        'labels': labels,
        'date': date,
        'transfer_pair_id': transferPairId,
        'updated_at': updatedAt,
        'is_deleted': isDeleted ? 1 : 0,
      };

  factory TransactionRecord.fromMap(Map<String, dynamic> map) => TransactionRecord(
        id: map['id'] as String,
        externalId: map['external_id'] as String?,
        accountId: map['account_id'] as String,
        categoryId: map['category_id'] as String?,
        amount: (map['amount'] as num).toDouble().abs(),
        type: map['type'] as String,
        paymentType: map['payment_type'] as String?,
        payee: map['payee'] as String?,
        note: map['note'] as String?,
        labels: map['labels'] as String?,
        date: (map['date'] as num).toInt(),
        transferPairId: map['transfer_pair_id'] as String?,
        updatedAt: (map['updated_at'] as num).toInt(),
        isDeleted: ((map['is_deleted'] as num?)?.toInt() ?? 0) != 0,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TransactionRecord &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          externalId == other.externalId &&
          accountId == other.accountId &&
          categoryId == other.categoryId &&
          amount == other.amount &&
          type == other.type &&
          paymentType == other.paymentType &&
          payee == other.payee &&
          note == other.note &&
          labels == other.labels &&
          date == other.date &&
          transferPairId == other.transferPairId &&
          updatedAt == other.updatedAt &&
          isDeleted == other.isDeleted;

  @override
  int get hashCode => Object.hash(
        id,
        externalId,
        accountId,
        categoryId,
        amount,
        type,
        paymentType,
        payee,
        note,
        labels,
        date,
        transferPairId,
        updatedAt,
        isDeleted,
      );
}
