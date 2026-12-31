import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class DeltaEvent {
  const DeltaEvent({
    required this.table,
    required this.op,
    required this.updatedAt,
    required this.data,
  });

  static const Set<String> allowedTables = {
    'accounts',
    'categories',
    'transactions',
  };

  final String table;
  final String op; // 'upsert' (soft deletes use op='upsert' with is_deleted=1)
  final int updatedAt;
  final Map<String, dynamic> data;

  factory DeltaEvent.upsert({
    required String table,
    required int updatedAt,
    required Map<String, dynamic> data,
  }) {
    assert(allowedTables.contains(table), 'Unsupported synced table: $table');
    return DeltaEvent(
      table: table,
      op: 'upsert',
      updatedAt: updatedAt,
      data: Map<String, dynamic>.from(data),
    );
  }

  Map<String, dynamic> toJson() => {
        'table': table,
        'op': op,
        'updated_at': updatedAt,
        'data': data,
      };

  String toJsonLine() => jsonEncode(toJson());

  static DeltaEvent parseLine(String line) {
    final decoded = jsonDecode(line);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Delta event line is not a JSON object.');
    }
    final table = decoded['table'];
    final op = decoded['op'];
    final updatedAt = decoded['updated_at'];
    final data = decoded['data'];

    if (table is! String || !allowedTables.contains(table)) {
      throw FormatException('Invalid delta table: $table');
    }
    if (op is! String || op.isEmpty) {
      throw FormatException('Invalid delta op: $op');
    }
    if (updatedAt is! num) {
      throw FormatException('Invalid delta updated_at: $updatedAt');
    }
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid delta data payload.');
    }
    final id = data['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Delta record missing primary key "id".');
    }

    return DeltaEvent(
      table: table,
      op: op,
      updatedAt: updatedAt.toInt(),
      data: data,
    );
  }
}
