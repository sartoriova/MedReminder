import '../../core/utils/date_utils.dart';
import '../../data/models/dose_schedule.dart';

/// Gera automaticamente o cronograma de doses a partir da programação.
///
/// Função pura (sem banco), o que facilita testes e permite calcular
/// cronogramas de qualquer período sob demanda.
class ScheduleGenerator {
  const ScheduleGenerator();

  /// Todos os horários de dose entre [from] e [to] (inclusive), em ordem.
  List<DateTime> occurrences(DoseSchedule s, DateTime from, DateTime to) {
    if (to.isBefore(from) || s.timesMinutes.isEmpty) return const [];
    final start = dateOnly(s.startDate);
    final end = s.endDate == null ? null : endOfDay(s.endDate!);
    final rangeEnd = (end != null && end.isBefore(to)) ? end : to;
    if (rangeEnd.isBefore(from)) return const [];

    final result = <DateTime>[];
    switch (s.type) {
      case FrequencyType.fixedTimes:
      case FrequencyType.weekdays:
        final times = List.of(s.timesMinutes)..sort();
        var day = dateOnly(from).isBefore(start) ? start : dateOnly(from);
        while (!day.isAfter(rangeEnd)) {
          final include =
              s.type == FrequencyType.fixedTimes || s.weekdays.contains(day.weekday);
          if (include) {
            for (final t in times) {
              final at = atMinutes(day, t);
              if (!at.isBefore(from) && !at.isAfter(rangeEnd) && !at.isBefore(start)) {
                result.add(at);
              }
            }
          }
          day = addDays(day, 1);
        }
      case FrequencyType.interval:
        final step = Duration(hours: s.intervalHours ?? 24);
        var at = atMinutes(start, s.timesMinutes.first);
        // Avança rapidamente até perto de `from` sem iterar dose a dose.
        if (at.isBefore(from)) {
          final skip = from.difference(at).inMinutes ~/ step.inMinutes;
          at = at.add(step * skip);
          while (at.isBefore(from)) {
            at = at.add(step);
          }
        }
        while (!at.isAfter(rangeEnd)) {
          result.add(at);
          at = at.add(step);
        }
    }
    return result;
  }

  /// Próxima dose estritamente depois de [after] (ou `null` se o tratamento acabou).
  DateTime? next(DoseSchedule s, DateTime after, {int lookAheadDays = 14}) {
    final from = after.add(const Duration(seconds: 1));
    final list = occurrences(s, from, addDays(from, lookAheadDays));
    return list.isEmpty ? null : list.first;
  }

  /// Verifica se [at] é um horário válido do cronograma.
  bool isOccurrence(DoseSchedule s, DateTime at) =>
      occurrences(s, at, at).any((o) => o == at);

  /// Total de doses no tratamento (null se contínuo).
  int? totalDoses(DoseSchedule s) {
    final end = s.endDate;
    if (end == null) return null;
    return occurrences(s, dateOnly(s.startDate), endOfDay(end)).length;
  }
}
