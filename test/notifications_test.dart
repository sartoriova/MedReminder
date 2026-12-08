import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:med_reminder/data/models/dose_log.dart';
import 'package:med_reminder/domain/services/settings_service.dart';
import 'package:med_reminder/notifications/notification_payload.dart';
import 'package:med_reminder/notifications/notification_planner.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late int g;
  late int medId;
  var now = DateTime(2026, 3, 10, 7);

  setUpAll(() => initializeDateFormatting('pt_BR'));

  setUp(() async {
    now = DateTime(2026, 3, 10, 7);
    env = await TestEnv.create(clock: () => now);
    g = await env.group();
    final m = await env.member(g, 'Maria Silva');
    medId = (await env.medicationService
            .create(g, env.medDraft(g, m.id!, stock: 2, minimum: 1), env.threeTimes(DateTime(2026, 3, 10), days: 2)))
        .id!;
  });
  tearDown(() => env.dispose());

  test('payload de dose ida e volta', () {
    final r = DoseRef(3, 7, DateTime(2026, 3, 10, 8));
    expect(DoseRef.fromPayload(r.toPayload()), r);
    expect(DoseRef.fromPayload('lixo'), isNull);
    expect(doseNotificationId(7, DateTime(2026, 3, 10, 8)),
        doseNotificationId(7, DateTime(2026, 3, 10, 8)));
    expect(doseNotificationId(7, DateTime(2026, 3, 10, 8)),
        isNot(doseNotificationId(7, DateTime(2026, 3, 10, 14))));
  });

  test('agenda lembretes futuros com remédio, dosagem e membro', () async {
    final plan = await env.reminders.resync(g);
    final doses = plan.where((p) => p.kind == PlannedKind.dose).toList();
    expect(doses.length, 6); // 2 dias x 3 horários, todos no futuro
    expect(doses.first.when, DateTime(2026, 3, 10, 8));
    expect(doses.first.title, contains('Maria'));
    expect(doses.first.body, contains('Paracetamol'));
    expect(doses.first.body, contains('500 mg'));
    expect(DoseRef.fromPayload(doses.first.payload)!.medicationId, medId);
    // Alerta de fim de tratamento no dia anterior ao término, 09:00.
    final end = plan.where((p) => p.kind == PlannedKind.treatmentEnding).single;
    expect(end.when, DateTime(2026, 3, 10, 9));
    expect(env.gateway.scheduled.length, plan.length);
  });

  test('dose registrada sai da agenda; adiada é reagendada no novo horário', () async {
    now = DateTime(2026, 3, 10, 8, 2);
    // Ação "Tomei" vinda da notificação.
    final ok = await env.reminders
        .handleAction(NotificationActions.take, DoseRef(g, medId, DateTime(2026, 3, 10, 8)), activeGroupId: g);
    expect(ok, isTrue);
    expect((await env.logs.find(g, medId, DateTime(2026, 3, 10, 8)))!.status, DoseStatus.taken);
    expect(env.gateway.cancelled, contains(doseNotificationId(medId, DateTime(2026, 3, 10, 8))));
    expect(env.gateway.scheduled.any((p) => p.when == DateTime(2026, 3, 10, 8)), isFalse);

    // "Adiar" às 14:01 -> novo lembrete às 14:16.
    now = DateTime(2026, 3, 10, 14, 1);
    await env.reminders
        .handleAction(NotificationActions.snooze, DoseRef(g, medId, DateTime(2026, 3, 10, 14)), activeGroupId: g);
    final snoozed = env.gateway.scheduled.firstWhere((p) => p.id == doseNotificationId(medId, DateTime(2026, 3, 10, 14)));
    expect(snoozed.when, DateTime(2026, 3, 10, 14, 16));
    expect(snoozed.title, contains('adiado'));

    // "Esqueci" não altera estoque.
    now = DateTime(2026, 3, 10, 20, 1);
    await env.reminders
        .handleAction(NotificationActions.skip, DoseRef(g, medId, DateTime(2026, 3, 10, 20)), activeGroupId: g);
    expect((await env.medicationService.get(g, medId)).stockQuantity, 1);
  });

  test('ação de outro grupo é ignorada', () async {
    final ok = await env.reminders.handleAction(
        NotificationActions.take, DoseRef(g, medId, DateTime(2026, 3, 10, 8)), activeGroupId: g + 1);
    expect(ok, isFalse);
    expect(await env.logs.find(g, medId, DateTime(2026, 3, 10, 8)), isNull);
  });

  test('notifica estoque baixo ao atingir o mínimo', () async {
    now = DateTime(2026, 3, 10, 8);
    await env.reminders.registerDose(DoseRef(g, medId, DateTime(2026, 3, 10, 8)), DoseStatus.taken);
    expect(env.gateway.shown.single.$2, contains('Estoque baixo'));
    expect(env.gateway.shown.single.$3, contains('Restam 1'));
  });

  test('respeita preferências e o limite de agendamentos', () async {
    await env.settingsService.save(g, const AppSettings(remindersEnabled: false, endingAlerts: false));
    expect(await env.reminders.resync(g), isEmpty);

    const planner = NotificationPlanner();
    final occ = await env.doseService.occurrences(g, now, DateTime(2026, 3, 12),
        now: now, tolerance: const Duration(hours: 3));
    final capped = planner.plan(
        groupId: g, occurrences: occ, medications: const [], settings: const AppSettings(), now: now, maxCount: 2);
    expect(capped.length, 2);
    expect(capped.first.when.isBefore(capped.last.when), isTrue);
  });
}
