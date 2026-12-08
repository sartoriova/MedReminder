import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_utils.dart';
import '../db/app_database.dart';
import '../models/group.dart';

/// Acesso a grupos, credenciais, sessões e preferências por grupo.
class GroupRepository {
  GroupRepository(this._db);
  final AppDatabase _db;

  Database get _d => _db.db;

  Future<int> insert({
    required String name,
    required String login,
    required String passwordHash,
    required String salt,
    required int iterations,
    DateTime? now,
  }) =>
      _d.insert('groups', {
        'name': name,
        'login': login,
        'password_hash': passwordHash,
        'password_salt': salt,
        'password_iterations': iterations,
        'created_at': toDbDateTime(now ?? DateTime.now()),
      });

  Future<bool> loginExists(String login) async {
    final r = await _d.query('groups',
        columns: ['id'], where: 'login = ? COLLATE NOCASE', whereArgs: [login], limit: 1);
    return r.isNotEmpty;
  }

  Future<Group?> findById(int id) async {
    final r = await _d.query('groups', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Group.fromMap(r.first);
  }

  /// Retorna o grupo e suas credenciais pelo login (sem diferenciar maiúsculas).
  Future<(Group, GroupCredentials)?> findWithCredentialsByLogin(String login) async {
    final r = await _d.query('groups',
        where: 'login = ? COLLATE NOCASE', whereArgs: [login], limit: 1);
    if (r.isEmpty) return null;
    return (Group.fromMap(r.first), _credentials(r.first));
  }

  Future<GroupCredentials?> credentials(int groupId) async {
    final r = await _d.query('groups', where: 'id = ?', whereArgs: [groupId], limit: 1);
    return r.isEmpty ? null : _credentials(r.first);
  }

  GroupCredentials _credentials(Map<String, Object?> m) => GroupCredentials(
        groupId: m['id'] as int,
        passwordHash: m['password_hash'] as String,
        salt: m['password_salt'] as String,
        iterations: m['password_iterations'] as int,
      );

  Future<void> updateName(int groupId, String name) async {
    await _d.update('groups', {'name': name}, where: 'id = ?', whereArgs: [groupId]);
    _db.notifyChanged();
  }

  Future<void> updatePassword(int groupId,
      {required String hash, required String salt, required int iterations}) async {
    await _d.update(
        'groups',
        {'password_hash': hash, 'password_salt': salt, 'password_iterations': iterations},
        where: 'id = ?',
        whereArgs: [groupId]);
  }

  /// Exclui o grupo e, em cascata, todos os seus dados.
  Future<void> delete(int groupId) async {
    await _d.delete('groups', where: 'id = ?', whereArgs: [groupId]);
    _db.notifyChanged();
  }

  // ---- Sessões ----

  Future<void> createSession(String tokenHash, int groupId) => _d.insert('sessions', {
        'token_hash': tokenHash,
        'group_id': groupId,
        'created_at': toDbDateTime(DateTime.now()),
      });

  Future<int?> groupIdForSession(String tokenHash) async {
    final r = await _d.query('sessions',
        columns: ['group_id'], where: 'token_hash = ?', whereArgs: [tokenHash], limit: 1);
    return r.isEmpty ? null : r.first['group_id'] as int;
  }

  Future<void> deleteSession(String tokenHash) =>
      _d.delete('sessions', where: 'token_hash = ?', whereArgs: [tokenHash]);

  Future<void> deleteSessionsExcept(int groupId, String keepTokenHash) => _d.delete('sessions',
      where: 'group_id = ? AND token_hash <> ?', whereArgs: [groupId, keepTokenHash]);

  // ---- Preferências ----

  Future<Map<String, String>> settings(int groupId) async {
    final r = await _d.query('app_settings', where: 'group_id = ?', whereArgs: [groupId]);
    return {for (final row in r) row['key'] as String: row['value'] as String};
  }

  Future<void> putSetting(int groupId, String key, String value) async {
    await _d.insert('app_settings', {'group_id': groupId, 'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
    _db.notifyChanged();
  }
}
