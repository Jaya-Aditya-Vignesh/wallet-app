import 'package:flutter/foundation.dart';

@immutable
class Category {
  const Category({
    required this.id,
    required this.name,
    this.parentId,
    required this.type,
    this.color,
    this.icon,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String id;
  final String name;
  final String? parentId;
  final String type; // 'expense' | 'income'
  final String? color;
  final String? icon;
  final int updatedAt;
  final bool isDeleted;

  bool get isSubcategory => parentId != null && parentId!.isNotEmpty;

  Category copyWith({
    String? id,
    String? name,
    String? parentId,
    bool clearParentId = false,
    String? type,
    String? color,
    bool clearColor = false,
    String? icon,
    bool clearIcon = false,
    int? updatedAt,
    bool? isDeleted,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      type: type ?? this.type,
      color: clearColor ? null : (color ?? this.color),
      icon: clearIcon ? null : (icon ?? this.icon),
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'parent_id': parentId,
        'type': type,
        'color': color,
        'icon': icon,
        'updated_at': updatedAt,
        'is_deleted': isDeleted ? 1 : 0,
      };

  factory Category.fromMap(Map<String, dynamic> map) => Category(
        id: map['id'] as String,
        name: map['name'] as String,
        parentId: map['parent_id'] as String?,
        type: map['type'] as String,
        color: map['color'] as String?,
        icon: map['icon'] as String?,
        updatedAt: (map['updated_at'] as num).toInt(),
        isDeleted: ((map['is_deleted'] as num?)?.toInt() ?? 0) != 0,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Category &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          parentId == other.parentId &&
          type == other.type &&
          color == other.color &&
          icon == other.icon &&
          updatedAt == other.updatedAt &&
          isDeleted == other.isDeleted;

  @override
  int get hashCode =>
      Object.hash(id, name, parentId, type, color, icon, updatedAt, isDeleted);
}
