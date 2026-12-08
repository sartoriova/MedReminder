import '../core/utils/formatters.dart';
import '../data/models/dose_log.dart';
import '../domain/services/dose_service.dart';
import '../domain/services/medication_service.dart';
import '../domain/services/settings_service.dart';
import 'notification_gateway.dart';
import 'notification_payload.dart';
import 'notification_planner.dart';

/// Orquestra lembretes: reagenda notificações, trata as ações (Tomei / Adiar /
/// Esqueci) e emite alertas de estoque baixo.
///
/// Usado tanto pelo app quanto pelo isolate de segundo plano das notificações.
class ReminderService {
  ReminderService({
    required this.gateway,
    required this._doses,
    required MedicationService medications,
    required this._settings,
    this._planner = const NotificationPlanner(),
    DateTime Function()? clock,
  })  : _meds = medications,
        _clock = clock ?? DateTime.now;

  final NotificationGateway gateway;
  final DoseService _doses;
  final MedicationService _meds;
  final SettingsService _settings;
  final NotificationPlanner _planner;
  final DateTime Function() _clock;

  /// Janela máxima de agendamento à frente.
  static const horizon = Duration(days: 30);

  /// Recalcula e reagenda todos os lembretes do grupo.
  Future<List<PlannedNotification>> resync(int groupId) async {
    final now = _clock();
    final settings = await _settings.load(groupId);
    final gw = gateway;
    if (gw is LocalNotificationGateway) gw.snoozeLabel = 'Adiar ${settings.snoozeMinutes} min';
    // Inclui as últimas horas para capturar doses adiadas cujo novo horário é futuro.
    final occ = await _doses.occurrences(
        groupId, now.subtract(const Duration(hours: 24)), now.add(horizon),
        now: now, tolerance: settings.missedTolerance);
    final meds = await _meds.overview(groupId, now: now);
    final plan = _planner.plan(
      groupId: groupId,
      occurrences: occ,
      medications: meds,
      settings: settings,
      now: now,
      maxCount: gateway.maxScheduled,
    );
    await gateway.replaceScheduled(plan);
    return plan;
  }

  /// Executa a ação escolhida na notificação. Retorna `false` se a ação não se aplica.
  Future<bool> handleAction(String actionId, DoseRef ref, {int? activeGroupId}) async {
    if (activeGroupId != null && activeGroupId != ref.groupId) return false;
    final status = switch (actionId) {
      NotificationActions.take => DoseStatus.taken,
      NotificationActions.snooze => DoseStatus.postponed,
      NotificationActions.skip => DoseStatus.missed,
      _ => null,
    };
    if (status == null) return false;
    await registerDose(ref, status);
    return true;
  }

  /// Registra a dose, remove a notificação exibida, avisa sobre estoque e reagenda.
  Future<DoseActionResult> registerDose(DoseRef ref, DoseStatus status) async {
    final settings = await _settings.load(ref.groupId);
    final result = await _doses.register(
      groupId: ref.groupId,
      medicationId: ref.medicationId,
      scheduledAt: ref.scheduledAt,
      status: status,
      now: _clock(),
      snoozeMinutes: settings.snoozeMinutes,
    );
    await gateway.cancel(doseNotificationId(ref.medicationId, ref.scheduledAt));
    await notifyLowStockIfNeeded(result, settings);
    await resync(ref.groupId);
    return result;
  }

  Future<void> notifyLowStockIfNeeded(DoseActionResult r, AppSettings settings) async {
    if (!settings.lowStockAlerts || !r.lowStockReached) return;
    final m = r.medication;
    await gateway.show(
      lowStockNotificationId(m.id!),
      'Estoque baixo: ${m.name}',
      'Restam ${Fmt.qty(m.stockQuantity)} ${m.form.unitFor(m.stockQuantity)} '
          '(${r.member.firstName}). É hora de repor o medicamento.',
      payload: medicationPayload(m.groupId, m.id!),
    );
  }

  Future<void> clearAll() => gateway.cancelAll();
}
