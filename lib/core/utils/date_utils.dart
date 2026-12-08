/// Utilitários de data/hora usados em todo o app.
///
/// Todas as datas são tratadas como horário local "de parede" (o horário que o
/// usuário vê no relógio). No banco elas são gravadas como texto ISO-8601 sem
/// fuso (`yyyy-MM-ddTHH:mm:ss`), o que mantém a ordenação lexicográfica igual à
/// cronológica e permite consultas por intervalo com índices.
library;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime endOfDay(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Soma dias de calendário (seguro contra mudanças de horário de verão).
DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days, d.hour, d.minute, d.second);

String _two(int v) => v.toString().padLeft(2, '0');

/// Grava data+hora local como texto ordenável.
String toDbDateTime(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}'
    'T${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

/// Grava somente a data.
String toDbDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime fromDbDateTime(String s) => DateTime.parse(s);

DateTime? fromDbDateTimeOrNull(Object? s) =>
    s == null ? null : DateTime.parse(s as String);

DateTime fromDbDate(String s) {
  final d = DateTime.parse(s);
  return DateTime(d.year, d.month, d.day);
}

/// Minutos desde a meia-noite -> "08:00".
String formatMinutes(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';

/// "08:00" -> 480. Lança [FormatException] para valores inválidos.
int parseMinutes(String hhmm) {
  final parts = hhmm.trim().split(':');
  if (parts.length != 2) throw FormatException('Horário inválido: $hhmm');
  final h = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  if (h < 0 || h > 23 || m < 0 || m > 59) {
    throw FormatException('Horário inválido: $hhmm');
  }
  return h * 60 + m;
}

DateTime atMinutes(DateTime day, int minutes) =>
    DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
