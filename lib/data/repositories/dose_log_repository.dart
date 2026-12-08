import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_utils.dart';
import '../db/app_database.dart';
import '../models/dose_log.dart';

/// Acesso aos registros de doses (histórico de administração).
class DoseLogRepository {
  DoseLogRepository(this._db);
  final AppDatabase _db;

  Future<DoseLog?> find(int groupId, int medicationId, DateTime scheduledAt,
      {DatabaseExecutor? ex}) async {
    final r = await (ex ?? _db.db).query('dose_logs',
        where: 'group_id = ? AND medication_id = ? AND scheduled_at = ?',
        whereArgs: [groupId, medicationId, toDbDateTime(scheduledAt)],
        limit: 1);
    return r.isEmpty ? null : DoseLog.fromMap(r.first);
  }

  /// Insere ou atualiza o registro de (medicamento, horário programado).
  Future<void> upsert(DoseLog log, {DatabaseExecutor? ex}) async {
    final e = ex ?? _db.db;
    final map = log.toMap()..remove('id');
    final n = await e.update('dose_logs', map,
        where: 'medication_id = ? AND scheduled_at = ?',
        whereArgs: [log.medicationId, toDbDateTime(log.scheduledAt)]);
    if (n == 0) {
      await e.insert('dose_logs', {...map, 'created_at': toDbDateTime(log.updatedAt)});
    }
  }

  /// Insere apenas se ainda não houver registro (usado para "esquecida" automática).
  Future<bool> insertIfAbsent(DoseLog log, {DatabaseExecutor? ex}) async {
    final map = log.toMap()..remove('id');
    final id = await (ex ?? _db.db).insert(
      'dose_logs',
      {...map, 'created_at': toDbDateTime(log.updatedAt)},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id > 0;
  }

  Future<void> delete(int groupId, int medicationId, DateTime scheduledAt,
      {DatabaseExecutor? ex}) async {
    await (ex ?? _db.db).delete('dose_logs',
        where: 'group_id = ? AND medication_id = ? AND scheduled_at = ?',
        whereArgs: [groupId, medicationId, toDbDateTime(scheduledAt)]);
  }

  /// Registros entre [from] e [to] (inclusive), opcionalmente filtrados.
  /// Usa o índice (group_id, scheduled_at) — consulta rápida mesmo com muitos dados.
  Future<List<DoseLog>> range(
    int groupId,
    DateTime from,
    DateTime to, {
    int? memberId,
    int? medicationId,
    DoseStatus? status,
    bool newestFirst = false,
    int? limit,
  }) async {
    final where = StringBuffer('group_id = ? AND scheduled_at >= ? AND scheduled_at <= ?');
    final args = <Object>[groupId, toDbDateTime(from), toDbDateTime(to)];
    if (memberId != null) {
      where.write(' AND member_id = ?');
      args.add(memberId);
    }
    if (medicationId != null) {
      where.write(' AND medication_id = ?');
      args.add(medicationId);
    }
    if (status != null) {
      where.write(' AND status = ?');
      args.add(status.name);
    }
    final r = await _db.db.query('dose_logs',
        where: where.toString(),
        whereArgs: args,
        orderBy: newestFirst ? 'scheduled_at DESC' : 'scheduled_at ASC',
        limit: limit);
    return r.map(DoseLog.fromMap).toList();
  }

  /// Doses adiadas ainda não resolvidas.
  Future<List<DoseLog>> postponed(int groupId, {DatabaseExecutor? ex}) async {
    final r = await (ex ?? _db.db).query('dose_logs',
        where: 'group_id = ? AND status = ?', whereArgs: [groupId, DoseStatus.postponed.name]);
    return r.map(DoseLog.fromMap).toList();
  }
}
