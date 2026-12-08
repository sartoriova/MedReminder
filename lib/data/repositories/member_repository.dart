import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/member.dart';

/// Acesso aos membros, sempre restrito ao grupo informado.
class MemberRepository {
  MemberRepository(this._db);
  final AppDatabase _db;

  Future<List<Member>> list(int groupId) async {
    final r = await _db.db.query('members',
        where: 'group_id = ?', whereArgs: [groupId], orderBy: 'name COLLATE NOCASE');
    return r.map(Member.fromMap).toList();
  }

  Future<Member?> find(int groupId, int id, {DatabaseExecutor? ex}) async {
    final r = await (ex ?? _db.db).query('members',
        where: 'id = ? AND group_id = ?', whereArgs: [id, groupId], limit: 1);
    return r.isEmpty ? null : Member.fromMap(r.first);
  }

  Future<int> insert(Member m) async {
    final id = await _db.db.insert('members', m.toMap()..remove('id'));
    _db.notifyChanged();
    return id;
  }

  Future<void> update(Member m) async {
    final map = m.toMap()
      ..remove('id')
      ..remove('created_at')
      ..remove('group_id');
    await _db.db.update('members', map,
        where: 'id = ? AND group_id = ?', whereArgs: [m.id, m.groupId]);
    _db.notifyChanged();
  }

  /// Remove o membro; medicamentos e registros dele são removidos em cascata.
  Future<int> delete(int groupId, int id) async {
    final n = await _db.db
        .delete('members', where: 'id = ? AND group_id = ?', whereArgs: [id, groupId]);
    _db.notifyChanged();
    return n;
  }

  Future<int> count(int groupId) async {
    final r = await _db.db
        .rawQuery('SELECT COUNT(*) AS c FROM members WHERE group_id = ?', [groupId]);
    return r.first['c'] as int;
  }

  Future<int> medicationCount(int groupId, int memberId) async {
    final r = await _db.db.rawQuery(
        'SELECT COUNT(*) AS c FROM medications WHERE group_id = ? AND member_id = ?',
        [groupId, memberId]);
    return r.first['c'] as int;
  }

  Future<int> deleteDemo(int groupId) async {
    final n = await _db.db
        .delete('members', where: 'group_id = ? AND is_demo = 1', whereArgs: [groupId]);
    _db.notifyChanged();
    return n;
  }
}
