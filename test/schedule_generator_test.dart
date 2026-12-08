import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/data/models/dose_schedule.dart';
import 'package:med_reminder/domain/services/schedule_generator.dart';

void main() {
  const gen = ScheduleGenerator();
  final start = DateTime(2026, 3, 10);

  test('exemplo do requisito: Paracetamol 08, 14, 20 por 5 dias = 15 doses', () {
    final s = DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [1200, 480, 840], // fora de ordem de propósito
        startDate: start,
        durationDays: 5);
    final all = gen.occurrences(s, DateTime(2026, 1, 1), DateTime(2026, 12, 31));
    expect(all.length, 15);
    expect(all.first, DateTime(2026, 3, 10, 8));
    expect(all[1], DateTime(2026, 3, 10, 14));
    expect(all.last, DateTime(2026, 3, 14, 20));
    expect(s.endDate, DateTime(2026, 3, 14));
    expect(gen.totalDoses(s), 15);
  });

  test('intervalo de 8 em 8 horas atravessa a meia-noite', () {
    final s = DoseSchedule(
        type: FrequencyType.interval,
        timesMinutes: const [7 * 60],
        intervalHours: 8,
        startDate: start,
        durationDays: 2);
    final all = gen.occurrences(s, start, DateTime(2026, 3, 20));
    expect(all, [
      DateTime(2026, 3, 10, 7),
      DateTime(2026, 3, 10, 15),
      DateTime(2026, 3, 10, 23),
      DateTime(2026, 3, 11, 7),
      DateTime(2026, 3, 11, 15),
      DateTime(2026, 3, 11, 23),
    ]);
    // Consulta no meio do período começa no ponto certo.
    expect(gen.occurrences(s, DateTime(2026, 3, 11, 8), DateTime(2026, 3, 11, 16)),
        [DateTime(2026, 3, 11, 15)]);
  });

  test('dias da semana específicos', () {
    final s = DoseSchedule(
        type: FrequencyType.weekdays,
        timesMinutes: const [9 * 60],
        weekdays: const {DateTime.monday, DateTime.friday},
        startDate: DateTime(2026, 3, 9), // segunda
        durationDays: 14);
    final all = gen.occurrences(s, DateTime(2026, 3, 1), DateTime(2026, 4, 30));
    expect(all.map((d) => d.weekday).toSet(), {DateTime.monday, DateTime.friday});
    expect(all.length, 4);
  });

  test('uso contínuo não tem término', () {
    final s = DoseSchedule(
        type: FrequencyType.fixedTimes, timesMinutes: const [480], startDate: start);
    expect(s.endDate, isNull);
    expect(gen.totalDoses(s), isNull);
    expect(gen.occurrences(s, start, DateTime(2027, 3, 9, 23, 59)).length, 365);
  });

  test('próxima dose, fim do tratamento e validação de horário', () {
    final s = DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [480, 1200],
        startDate: start,
        durationDays: 2);
    expect(gen.next(s, DateTime(2026, 3, 9)), DateTime(2026, 3, 10, 8));
    expect(gen.next(s, DateTime(2026, 3, 10, 8)), DateTime(2026, 3, 10, 20));
    expect(gen.next(s, DateTime(2026, 3, 11, 21)), isNull);
    expect(gen.isOccurrence(s, DateTime(2026, 3, 11, 20)), isTrue);
    expect(gen.isOccurrence(s, DateTime(2026, 3, 11, 21)), isFalse);
    expect(gen.isOccurrence(s, DateTime(2026, 3, 12, 8)), isFalse);
  });
}
