import 'package:intl/intl.dart';

import 'date_utils.dart';

/// Formatação de textos exibidos ao usuário (pt-BR).
class Fmt {
  Fmt._();

  static final _time = DateFormat('HH:mm', 'pt_BR');
  static final _date = DateFormat('dd/MM/yyyy', 'pt_BR');
  static final _dayMonth = DateFormat("d 'de' MMMM", 'pt_BR');
  static final _weekdayLong = DateFormat("EEEE, d 'de' MMMM", 'pt_BR');
  static final _weekdayShort = DateFormat('EEE', 'pt_BR');
  static final _dateTime = DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR');
  static final _shortDate = DateFormat('dd/MM', 'pt_BR');

  static String time(DateTime d) => _time.format(d);
  static String date(DateTime d) => _date.format(d);
  static String shortDate(DateTime d) => _shortDate.format(d);
  static String dayMonth(DateTime d) => _dayMonth.format(d);
  static String dateTime(DateTime d) => _dateTime.format(d);
  static String weekdayShort(DateTime d) {
    final s = _weekdayShort.format(d).replaceAll('.', '');
    return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }

  static String weekdayLong(DateTime d) {
    final s = _weekdayLong.format(d);
    return s[0].toUpperCase() + s.substring(1);
  }

  /// "Hoje", "Amanhã", "Ontem" ou a data por extenso.
  static String relativeDay(DateTime d, {DateTime? now}) {
    final today = dateOnly(now ?? DateTime.now());
    final diff = dateOnly(d).difference(today).inDays;
    if (diff == 0) return 'Hoje';
    if (diff == 1) return 'Amanhã';
    if (diff == -1) return 'Ontem';
    return weekdayLong(d);
  }

  /// "Hoje às 08:00", "Amanhã às 14:00", "12/03 às 20:00".
  static String relativeDateTime(DateTime d, {DateTime? now}) {
    final today = dateOnly(now ?? DateTime.now());
    final diff = dateOnly(d).difference(today).inDays;
    if (diff == 0) return 'Hoje às ${time(d)}';
    if (diff == 1) return 'Amanhã às ${time(d)}';
    if (diff == -1) return 'Ontem às ${time(d)}';
    return '${shortDate(d)} às ${time(d)}';
  }

  /// Quantidades: 10 -> "10", 2.5 -> "2,5".
  static String qty(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return NumberFormat('#,##0.##', 'pt_BR').format(v);
  }

  static String percent(double ratio) => '${(ratio * 100).round()}%';

  static String plural(int n, String singular, String plural) =>
      '$n ${n == 1 ? singular : plural}';
}
