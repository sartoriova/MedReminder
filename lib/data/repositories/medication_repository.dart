import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_utils.dart';
import '../db/app_database.dart';
import '../models/dose_schedule.dart';
import '../models/medication.dart';
import '../models/stock_movement.dart';

/// Acesso a medicamentos, programações e movimentações de estoque.
class MedicationRepository {
  MedicationRepository(this._db);
  final AppDatabase _db;

  Future<List<Medication>> list(int groupId, {int? memberId, bool onlyActive = false}) async {
    final where = StringBuffer('group_id = ?');
    final args = <Object>[groupId];
    if (memberId != null) {
      where.write(' AND member_id = ?');
      args.add(memberId);
    }
    if (onlyActive) where.write(' AND active = 1');
    final r = await _db.db.query('medications',
        where: where.toString(), whereArgs: args, orderBy: 'name COLLATE NOCASE');
    return r.map(Medication.fromMap).toList();
  }

  Future<Medication?> find(int groupId, int id, {DatabaseExecutor? ex}) async {
    final r = await (ex ?? _db.db).query('medications',
        where: 'id = ? AND group_id = ?', whereArgs: [id, groupId], limit: 1);
    return r.isEmpty ? null : Medication.fromMap(r.first);
  }

  Future<int> count(int groupId) async {
    final r = await _db.db.rawQuery(
        'SELECT COUNT(*) AS c FROM medications WHERE group_id = ? AND active = 1', [groupId]);
    return r.first['c'] as int;
  }

  Future<DoseSchedule?> schedule(int medicationId, {DatabaseExecutor? ex}) async {
    final r = await (ex ?? _db.db).query('dose_schedules',
        where: 'medication_id = ?', whereArgs: [medicationId], limit: 1);
    return r.isEmpty ? null : DoseSchedule.fromMap(r.first);
  }

  /// Programações de todos os medicamentos do grupo, indexadas por medicamento.
  Future<Map<int, DoseSchedule>> schedulesForGroup(int groupId) async {
    final r = await _db.db.rawQuery('''
      SELECT s.* FROM dose_schedules s
      JOIN medications m ON m.id = s.medication_id
      WHERE m.group_id = ?''', [groupId]);
    return {for (final row in r) row['medication_id'] as int: DoseSchedule.fromMap(row)};
  }

  /// Insere medicamento + programação + movimento de estoque inicial (atômico).
  Future<int> insertWithSchedule(Medication m, DoseSchedule s) async {
    final id = await _db.transaction((txn) async {
      final id = await txn.insert('medications', m.toMap()..remove('id'));
      await txn.insert('dose_schedules', s.toMap(id)..remove('id'));
      if (m.stockQuantity > 0) {
        await insertMovement(
          StockMovement(
            medicationId: id,
            delta: m.stockQuantity,
            quantityAfter: m.stockQuantity,
            reason: StockReason.initial,
            createdAt: DateTime.now(),
          ),
          ex: txn,
        );
      }
      return id;
    });
    _db.notifyChanged();
    return id;
  }

  /// Atualiza medicamento e (opcionalmente) a programação, de forma atômica.
  /// Alterações de estoque pela edição geram movimentação de ajuste.
  Future<void> updateWithSchedule(Medication m, DoseSchedule? s) async {
    await _db.transaction((txn) async {
      final old = await find(m.groupId, m.id!, ex: txn);
      final map = m.toMap()
        ..remove('id')
        ..remove('created_at')
        ..remove('group_id');
      await txn.update('medications', map,
          where: 'id = ? AND group_id = ?', whereArgs: [m.id, m.groupId]);
      if (s != null) await upsertSchedule(m.id!, s, ex: txn);
      if (old != null && old.stockQuantity != m.stockQuantity) {
        await insertMovement(
          StockMovement(
            medicationId: m.id!,
            delta: m.stockQuantity - old.stockQuantity,
            quantityAfter: m.stockQuantity,
            reason: StockReason.adjustment,
            note: 'Alterado na edição do medicamento',
            createdAt: DateTime.now(),
          ),
          ex: txn,
        );
      }
    });
    _db.notifyChanged();
  }

  Future<void> upsertSchedule(int medicationId, DoseSchedule s, {DatabaseExecutor? ex}) async {
    final e = ex ?? _db.db;
    final map = s.toMap(medicationId)..remove('id');
    final n = await e.update('dose_schedules', map,
        where: 'medication_id = ?', whereArgs: [medicationId]);
    if (n == 0) await e.insert('dose_schedules', map);
    if (ex == null) _db.notifyChanged();
  }

  Future<int> delete(int groupId, int id) async {
    final n = await _db.db
        .delete('medications', where: 'id = ? AND group_id = ?', whereArgs: [id, groupId]);
    _db.notifyChanged();
    return n;
  }

  // ---- Estoque ----

  Future<void> setStockFields(int groupId, int medicationId,
      {required double quantity, double? minimum, DatabaseExecutor? ex}) async {
    await (ex ?? _db.db).update(
      'medications',
      {
        'stock_quantity': quantity,
        'stock_minimum': ?minimum,
        'updated_at': toDbDateTime(DateTime.now()),
      },
      where: 'id = ? AND group_id = ?',
      whereArgs: [medicationId, groupId],
    );
  }

  Future<void> insertMovement(StockMovement mv, {DatabaseExecutor? ex}) async {
    await (ex ?? _db.db).insert('stock_movements', mv.toMap()..remove('id'));
  }

  Future<List<StockMovement>> movements(int groupId, int medicationId, {int limit = 50}) async {
    final r = await _db.db.rawQuery('''
      SELECT sm.* FROM stock_movements sm
      JOIN medications m ON m.id = sm.medication_id
      WHERE m.group_id = ? AND sm.medication_id = ?
      ORDER BY sm.id DESC LIMIT ?''', [groupId, medicationId, limit]);
    return r.map(StockMovement.fromMap).toList();
  }
}
