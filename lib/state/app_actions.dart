import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/dose_log.dart';
import '../data/models/dose_schedule.dart';
import '../data/models/medication.dart';
import '../data/models/member.dart';
import '../domain/services/dose_service.dart';
import '../domain/services/settings_service.dart';
import '../domain/services/stock_service.dart';
import '../notifications/notification_payload.dart';
import 'providers.dart';

/// Casos de uso chamados pelas telas. Cada ação altera os dados pelo serviço
/// correspondente e mantém os lembretes sincronizados.
class AppActions {
  AppActions(this._ref);
  final Ref _ref;

  int get _groupId => _ref.read(groupIdProvider);

  Future<void> _resync() async {
    try {
      await _ref.read(reminderServiceProvider).resync(_groupId);
    } catch (_) {
      // Falha ao agendar não deve impedir a operação principal.
    }
  }

  // ---- Doses ----

  Future<DoseActionResult> registerDose(DoseRef ref, DoseStatus status) =>
      _ref.read(reminderServiceProvider).registerDose(ref, status);

  Future<void> undoDose(DoseRef ref) async {
    await _ref.read(doseServiceProvider).undo(ref.groupId, ref.medicationId, ref.scheduledAt);
    await _resync();
  }

  // ---- Medicamentos ----

  Future<Medication> createMedication(Medication med, DoseSchedule schedule) async {
    final m = await _ref.read(medicationServiceProvider).create(_groupId, med, schedule);
    await _resync();
    return m;
  }

  Future<void> updateMedication(Medication med, DoseSchedule schedule) async {
    await _ref.read(medicationServiceProvider).update(_groupId, med, schedule: schedule);
    await _resync();
  }

  Future<void> updateSchedule(int medicationId, DoseSchedule schedule) async {
    await _ref.read(medicationServiceProvider).updateSchedule(_groupId, medicationId, schedule);
    await _resync();
  }

  Future<void> deleteMedication(int id) async {
    await _ref.read(medicationServiceProvider).delete(_groupId, id);
    await _resync();
  }

  // ---- Membros ----

  Future<Member> createMember(Member m) => _ref.read(memberServiceProvider).create(_groupId, m);

  Future<void> updateMember(Member m) async {
    await _ref.read(memberServiceProvider).update(_groupId, m);
    await _resync(); // nome aparece nas notificações
  }

  Future<void> deleteMember(int id) async {
    await _ref.read(memberServiceProvider).delete(_groupId, id);
    await _resync();
  }

  // ---- Estoque ----

  Future<StockChange> setStock(int medId, double qty, {String? note}) =>
      _ref.read(stockServiceProvider).setQuantity(_groupId, medId, qty, note: note);

  Future<StockChange> restock(int medId, double amount, {String? note}) =>
      _ref.read(stockServiceProvider).restock(_groupId, medId, amount, note: note);

  Future<void> setStockMinimum(int medId, double min) =>
      _ref.read(stockServiceProvider).setMinimum(_groupId, medId, min);

  // ---- Configurações / dados ----

  Future<void> saveSettings(AppSettings s) async {
    await _ref.read(settingsServiceProvider).save(_groupId, s);
    await _resync();
  }

  Future<void> seedDemo() async {
    await _ref.read(demoDataServiceProvider).seed(_groupId);
    await _resync();
  }

  Future<int> removeDemo() async {
    final n = await _ref.read(demoDataServiceProvider).removeDemo(_groupId);
    await _resync();
    return n;
  }

  /// Ao voltar para o app: marca esquecidas, reagenda e atualiza as telas
  /// (ações feitas pela notificação em segundo plano aparecem imediatamente).
  Future<void> refreshOnResume() async {
    final settings = _ref.read(currentSettingsProvider);
    try {
      await _ref.read(doseServiceProvider).reconcileMissed(_groupId,
          now: _ref.read(clockProvider)(), tolerance: settings.missedTolerance);
    } catch (_) {}
    await _resync();
    _ref.read(databaseProvider).notifyChanged();
  }
}

final appActionsProvider = Provider((ref) => AppActions(ref));
