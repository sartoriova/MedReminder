import 'dart:convert';

import '../../data/db/app_database.dart';

/// Exporta os dados do grupo em JSON (portabilidade/acesso - LGPD).
/// Credenciais e tokens de sessão nunca são exportados.
class DataExportService {
  DataExportService(this._db);
  final AppDatabase _db;

  Future<String> exportJson(int groupId) async {
    final d = _db.db;
    final group = await d.query('groups',
        columns: ['name', 'login', 'created_at'], where: 'id = ?', whereArgs: [groupId]);
    final members = await d.query('members', where: 'group_id = ?', whereArgs: [groupId]);
    final meds = await d.query('medications', where: 'group_id = ?', whereArgs: [groupId]);
    final schedules = await d.rawQuery('''
      SELECT s.* FROM dose_schedules s JOIN medications m ON m.id = s.medication_id
      WHERE m.group_id = ?''', [groupId]);
    final logs = await d.query('dose_logs',
        where: 'group_id = ?', whereArgs: [groupId], orderBy: 'scheduled_at');
    final stock = await d.rawQuery('''
      SELECT sm.* FROM stock_movements sm JOIN medications m ON m.id = sm.medication_id
      WHERE m.group_id = ? ORDER BY sm.created_at''', [groupId]);
    return const JsonEncoder.withIndent('  ').convert({
      'exportado_em': DateTime.now().toIso8601String(),
      'grupo': group.isEmpty ? null : group.first,
      'membros': members,
      'medicamentos': meds,
      'programacoes': schedules,
      'registros_de_doses': logs,
      'movimentacoes_de_estoque': stock,
    });
  }
}
