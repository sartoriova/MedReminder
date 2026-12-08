import '../../core/utils/date_utils.dart';

/// Como as doses se repetem.
enum FrequencyType {
  /// Todos os dias nos horários informados.
  fixedTimes('Todos os dias'),

  /// A cada N horas a partir do primeiro horário.
  interval('A cada X horas'),

  /// Somente em alguns dias da semana, nos horários informados.
  weekdays('Dias da semana');

  const FrequencyType(this.label);
  final String label;

  static FrequencyType fromName(String n) =>
      FrequencyType.values.firstWhere((f) => f.name == n, orElse: () => FrequencyType.fixedTimes);
}

/// Programação de doses de um medicamento (1:1 com o medicamento).
class DoseSchedule {
  const DoseSchedule({
    this.id,
    this.medicationId,
    required this.type,
    required this.timesMinutes,
    this.intervalHours,
    this.weekdays = const {},
    required this.startDate,
    this.durationDays,
    this.trackingFrom,
  });

  final int? id;
  final int? medicationId;
  final FrequencyType type;

  /// Horários em minutos desde a meia-noite, ordenados.
  /// Para [FrequencyType.interval], apenas o primeiro é usado (horário inicial).
  final List<int> timesMinutes;
  final int? intervalHours;

  /// Dias da semana (1 = segunda ... 7 = domingo), para [FrequencyType.weekdays].
  final Set<int> weekdays;
  final DateTime startDate;

  /// Duração em dias. `null` = uso contínuo (sem data de término).
  final int? durationDays;

  /// A partir de quando as doses calculadas passam a ser acompanhadas
  /// (pendentes/esquecidas). Doses anteriores só aparecem se tiverem registro.
  /// Evita "esquecidas" falsas ao cadastrar um tratamento já iniciado ou ao
  /// alterar horários no meio do tratamento.
  final DateTime? trackingFrom;

  bool get isContinuous => durationDays == null;

  /// Último dia do tratamento (inclusivo) ou `null` se contínuo.
  DateTime? get endDate =>
      durationDays == null ? null : addDays(dateOnly(startDate), durationDays! - 1);

  /// Descrição curta, ex.: "3x ao dia · 08:00, 14:00, 20:00".
  String get summary {
    switch (type) {
      case FrequencyType.fixedTimes:
        return '${timesMinutes.length}x ao dia · ${timesMinutes.map(formatMinutes).join(', ')}';
      case FrequencyType.interval:
        return 'A cada ${intervalHours}h · a partir das ${formatMinutes(timesMinutes.first)}';
      case FrequencyType.weekdays:
        const names = ['', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
        final days = (weekdays.toList()..sort()).map((d) => names[d]).join(', ');
        return '$days · ${timesMinutes.map(formatMinutes).join(', ')}';
    }
  }

  factory DoseSchedule.fromMap(Map<String, Object?> m) => DoseSchedule(
        id: m['id'] as int,
        medicationId: m['medication_id'] as int,
        type: FrequencyType.fromName(m['frequency_type'] as String),
        timesMinutes: _parseIntList(m['times'] as String),
        intervalHours: m['interval_hours'] as int?,
        weekdays: _parseIntList(m['weekdays'] as String? ?? '').toSet(),
        startDate: fromDbDate(m['start_date'] as String),
        durationDays: m['duration_days'] as int?,
        trackingFrom: fromDbDateTimeOrNull(m['tracking_from']),
      );

  Map<String, Object?> toMap(int medicationId) => {
        if (id != null) 'id': id,
        'medication_id': medicationId,
        'frequency_type': type.name,
        'times': (List.of(timesMinutes)..sort()).join(','),
        'interval_hours': intervalHours,
        'weekdays': (weekdays.toList()..sort()).join(','),
        'start_date': toDbDate(startDate),
        'duration_days': durationDays,
        'end_date': endDate == null ? null : toDbDate(endDate!),
        'tracking_from': trackingFrom == null ? null : toDbDateTime(trackingFrom!),
      };

  /// Mesma regra de repetição (ignora id e [trackingFrom]).
  bool sameRuleAs(DoseSchedule o) =>
      type == o.type &&
      (List.of(timesMinutes)..sort()).join(',') == (List.of(o.timesMinutes)..sort()).join(',') &&
      (type != FrequencyType.interval || intervalHours == o.intervalHours) &&
      (type != FrequencyType.weekdays ||
          (weekdays.toList()..sort()).join(',') == (o.weekdays.toList()..sort()).join(',')) &&
      dateOnly(startDate) == dateOnly(o.startDate) &&
      durationDays == o.durationDays;

  DoseSchedule copyWith({
    int? id,
    int? medicationId,
    FrequencyType? type,
    List<int>? timesMinutes,
    int? intervalHours,
    Set<int>? weekdays,
    DateTime? startDate,
    int? durationDays,
    bool continuous = false,
    DateTime? trackingFrom,
  }) =>
      DoseSchedule(
        id: id ?? this.id,
        medicationId: medicationId ?? this.medicationId,
        type: type ?? this.type,
        timesMinutes: timesMinutes ?? this.timesMinutes,
        intervalHours: intervalHours ?? this.intervalHours,
        weekdays: weekdays ?? this.weekdays,
        startDate: startDate ?? this.startDate,
        durationDays: continuous ? null : (durationDays ?? this.durationDays),
        trackingFrom: trackingFrom ?? this.trackingFrom,
      );
}

List<int> _parseIntList(String s) =>
    s.trim().isEmpty ? <int>[] : s.split(',').map((e) => int.parse(e.trim())).toList();
