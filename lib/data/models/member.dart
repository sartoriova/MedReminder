import '../../core/utils/date_utils.dart';

/// Pessoa do grupo que utiliza medicamentos. Não possui login próprio.
class Member {
  const Member({
    this.id,
    required this.groupId,
    required this.name,
    this.relation,
    this.birthDate,
    this.notes,
    this.colorIndex = 0,
    this.isDemo = false,
    this._createdAt,
  });

  final int? id;
  final int groupId;
  final String name;
  final String? relation;
  final DateTime? birthDate;
  final String? notes;
  final int colorIndex;
  final bool isDemo;
  final DateTime? _createdAt;

  DateTime get createdAt => _createdAt ?? DateTime.now();

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  int? ageAt(DateTime now) {
    final b = birthDate;
    if (b == null) return null;
    var age = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) age--;
    return age;
  }

  factory Member.fromMap(Map<String, Object?> m) => Member(
        id: m['id'] as int,
        groupId: m['group_id'] as int,
        name: m['name'] as String,
        relation: m['relation'] as String?,
        birthDate: m['birth_date'] == null ? null : fromDbDate(m['birth_date'] as String),
        notes: m['notes'] as String?,
        colorIndex: (m['color_index'] as int?) ?? 0,
        isDemo: (m['is_demo'] as int? ?? 0) == 1,
        createdAt: fromDbDateTime(m['created_at'] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'group_id': groupId,
        'name': name.trim(),
        'relation': _blankToNull(relation),
        'birth_date': birthDate == null ? null : toDbDate(birthDate!),
        'notes': _blankToNull(notes),
        'color_index': colorIndex,
        'is_demo': isDemo ? 1 : 0,
        'created_at': toDbDateTime(createdAt),
      };

  Member copyWith({
    int? id,
    String? name,
    String? relation,
    DateTime? birthDate,
    bool clearBirthDate = false,
    String? notes,
    int? colorIndex,
  }) =>
      Member(
        id: id ?? this.id,
        groupId: groupId,
        name: name ?? this.name,
        relation: relation ?? this.relation,
        birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
        notes: notes ?? this.notes,
        colorIndex: colorIndex ?? this.colorIndex,
        isDemo: isDemo,
        createdAt: _createdAt,
      );
}

String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
