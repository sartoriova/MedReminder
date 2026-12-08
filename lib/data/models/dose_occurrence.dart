import 'dose_log.dart';
import 'dose_schedule.dart';
import 'medication.dart';
import 'member.dart';

/// Situação efetiva de uma dose no cronograma (registrada ou calculada).
enum OccurrenceState {
  /// Ainda vai acontecer.
  upcoming('Próxima'),

  /// Horário já passou, dentro da tolerância, sem registro.
  overdue('Atrasada'),
  taken('Tomada'),
  postponed('Adiada'),
  missed('Esquecida');

  const OccurrenceState(this.label);
  final String label;

  bool get isPending => this == upcoming || this == overdue || this == postponed;
}

/// Uma dose do cronograma: medicamento + horário programado + registro (se houver).
class DoseOccurrence {
  const DoseOccurrence({
    required this.medication,
    required this.member,
    required this.scheduledAt,
    this.log,
    required this.state,
  });

  final Medication medication;
  final Member member;
  final DateTime scheduledAt;
  final DoseLog? log;
  final OccurrenceState state;

  /// Horário efetivo do próximo lembrete (considera adiamento).
  DateTime get effectiveTime =>
      state == OccurrenceState.postponed && log?.postponedUntil != null
          ? log!.postponedUntil!
          : scheduledAt;

  String get key => '${medication.id}|${scheduledAt.toIso8601String()}';
}

/// Medicamento com membro, programação e informações derivadas (para listagens).
class MedicationOverview {
  const MedicationOverview({
    required this.medication,
    required this.member,
    required this.schedule,
    this.nextDose,
  });

  final Medication medication;
  final Member member;
  final DoseSchedule? schedule;
  final DateTime? nextDose;

  bool isEndingSoon(DateTime now, {int withinDays = 3}) {
    final end = schedule?.endDate;
    if (end == null) return false;
    final today = DateTime(now.year, now.month, now.day);
    final diff = end.difference(today).inDays;
    return diff >= 0 && diff < withinDays;
  }

  bool isFinished(DateTime now) {
    final end = schedule?.endDate;
    if (end == null) return false;
    return DateTime(now.year, now.month, now.day).isAfter(end);
  }
}
