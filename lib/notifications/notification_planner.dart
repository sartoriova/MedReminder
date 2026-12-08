import '../core/utils/date_utils.dart';
import '../core/utils/formatters.dart';
import '../data/models/dose_occurrence.dart';
import '../domain/services/settings_service.dart';
import 'notification_payload.dart';

enum PlannedKind { dose, treatmentEnding }

/// Notificação a ser agendada no sistema operacional.
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
    required this.payload,
    required this.kind,
  });

  final int id;
  final DateTime when;
  final String title;
  final String body;
  final String payload;
  final PlannedKind kind;
}

/// Decide quais lembretes agendar (lógica pura, testável sem o plugin).
///
/// O Android limita a quantidade de alarmes por app (~500) e o iOS mantém só
/// 64 notificações pendentes; por isso agendamos as próximas [maxCount] e o app
/// reagenda sempre que é aberto ou que uma dose é registrada.
class NotificationPlanner {
  const NotificationPlanner();

  List<PlannedNotification> plan({
    required int groupId,
    required List<DoseOccurrence> occurrences,
    required List<MedicationOverview> medications,
    required AppSettings settings,
    required DateTime now,
    required int maxCount,
  }) {
    final list = <PlannedNotification>[];
    if (settings.remindersEnabled) {
      for (final o in occurrences) {
        final pendingFuture = (o.state == OccurrenceState.upcoming && o.scheduledAt.isAfter(now)) ||
            (o.state == OccurrenceState.postponed && o.effectiveTime.isAfter(now));
        if (!pendingFuture) continue;
        list.add(doseNotification(groupId, o));
      }
    }
    if (settings.endingAlerts) {
      for (final m in medications) {
        final end = m.schedule?.endDate;
        if (end == null) continue;
        final at = atMinutes(addDays(end, -1), 9 * 60);
        if (!at.isAfter(now) || !at.isAfter(atMinutes(m.schedule!.startDate, 0))) continue;
        list.add(PlannedNotification(
          id: endingNotificationId(m.medication.id!),
          when: at,
          title: 'Tratamento terminando',
          body: 'O tratamento de ${m.member.firstName} com ${m.medication.name} '
              'termina amanhã (${Fmt.shortDate(end)}).',
          payload: medicationPayload(groupId, m.medication.id!),
          kind: PlannedKind.treatmentEnding,
        ));
      }
    }
    list.sort((a, b) => a.when.compareTo(b.when));
    return list.take(maxCount).toList();
  }

  static PlannedNotification doseNotification(int groupId, DoseOccurrence o) {
    final med = o.medication;
    final amount = '${Fmt.qty(med.doseAmount)} ${med.form.unitFor(med.doseAmount)}';
    final postponed = o.state == OccurrenceState.postponed;
    return PlannedNotification(
      id: doseNotificationId(med.id!, o.scheduledAt),
      when: o.effectiveTime,
      title: postponed
          ? 'Lembrete adiado: ${o.member.firstName}'
          : 'Hora do remédio de ${o.member.firstName}',
      body: '${med.name} ${med.dosage} · $amount'
          '${postponed ? ' (dose das ${Fmt.time(o.scheduledAt)})' : ' · ${Fmt.time(o.scheduledAt)}'}',
      payload: DoseRef(groupId, med.id!, o.scheduledAt).toPayload(),
      kind: PlannedKind.dose,
    );
  }
}
