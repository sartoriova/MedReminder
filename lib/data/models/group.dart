import '../../core/utils/date_utils.dart';

/// Grupo familiar. Possui um único login/senha compartilhados por todos.
class Group {
  const Group({
    required this.id,
    required this.name,
    required this.login,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String login;
  final DateTime createdAt;

  factory Group.fromMap(Map<String, Object?> m) => Group(
        id: m['id'] as int,
        name: m['name'] as String,
        login: m['login'] as String,
        createdAt: fromDbDateTime(m['created_at'] as String),
      );

  Group copyWith({String? name}) =>
      Group(id: id, name: name ?? this.name, login: login, createdAt: createdAt);
}

/// Credenciais armazenadas (nunca a senha em texto puro).
class GroupCredentials {
  const GroupCredentials({
    required this.groupId,
    required this.passwordHash,
    required this.salt,
    required this.iterations,
  });

  final int groupId;
  final String passwordHash;
  final String salt;
  final int iterations;
}
