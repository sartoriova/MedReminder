import '../../core/utils/date_utils.dart';
import '../../data/models/dose_occurrence.dart';
import '../../data/models/medication.dart';
import '../../data/models/member.dart';
import '../../data/repositories/member_repository.dart';
import 'dose_service.dart';
import 'medication_service.dart';

/// Contagens de doses em um período.
class DoseStats {
  const DoseStats({
    this.taken = 0,
    this.missed = 0,
    this.postponed = 0,
    this.overdue = 0,
    this.upcoming = 0,
  });

  final int taken;
  final int missed;
  final int postponed;
  final int overdue;
  final int upcoming;

  int get total => taken + missed + postponed + overdue + upcoming;

  /// Pendentes: ainda podem ser tomadas.
  int get pending => postponed + overdue + upcoming;

  /// Adesão = tomadas / (tomadas + esquecidas). `null` sem doses concluídas.
  double? get adherence {
    final done = taken + missed;
    return done == 0 ? null : taken / done;
  }

  static DoseStats from(Iterable<DoseOccurrence> list) {
    var t = 0, m = 0, p = 0, o = 0, u = 0;
    for (final d in list) {
      switch (d.state) {
        case OccurrenceState.taken:
          t++;
        case OccurrenceState.missed:
          m++;
        case OccurrenceState.postponed:
          p++;
        case OccurrenceState.overdue:
          o++;
        case OccurrenceState.upcoming:
          u++;
      }
    }
    return DoseStats(taken: t, missed: m, postponed: p, overdue: o, upcoming: u);
  }
}

class DayStats {
  const DayStats(this.day, this.stats);
  final DateTime day;
  final DoseStats stats;
}

class MemberStats {
  const MemberStats(this.member, this.stats);
  final Member member;
  final DoseStats stats;
}

class MedicationStats {
  const MedicationStats(this.medication, this.member, this.stats);
  final Medication medication;
  final Member member;
  final DoseStats stats;
}

class ReportData {
  const ReportData({
    required this.from,
    required this.to,
    required this.stats,
    required this.days,
    required this.byMember,
    required this.byMedication,
    required this.stock,
  });

  final DateTime from;
  final DateTime to;
  final DoseStats stats;
  final List<DayStats> days;
  final List<MemberStats> byMember;
  final List<MedicationStats> byMedication;
  final List<MedicationOverview> stock;
}

class DashboardData {
  const DashboardData({
    required this.medicationCount,
    required this.memberCount,
    required this.today,
    required this.todayDoses,
    required this.nextDoses,
    required this.lowStock,
    required this.endingSoon,
    required this.week,
  });

  final int medicationCount;
  final int memberCount;
  final DoseStats today;
  final List<DoseOccurrence> todayDoses;

  /// Doses que precisam de atenção agora ou em breve (atrasadas, adiadas e próximas).
  final List<DoseOccurrence> nextDoses;
  final List<MedicationOverview> lowStock;
  final List<MedicationOverview> endingSoon;
  final DoseStats week;
}

/// Indicadores do dashboard e dos relatórios.
class ReportService {
  ReportService(this._doses, this._meds, this._members);
  final DoseService _doses;
  final MedicationService _meds;
  final MemberRepository _members;

  Future<DashboardData> dashboard(int groupId,
      {required DateTime now,
      required Duration tolerance,
      int endingSoonDays = 3,
      int? memberId}) async {
    final overview = await _meds.overview(groupId, memberId: memberId, now: now);
    final today = await _doses.occurrences(groupId, startOfDay(now), endOfDay(now),
        memberId: memberId, now: now, tolerance: tolerance);
    final week = await _doses.occurrences(
        groupId, startOfDay(addDays(now, -6)), now,
        memberId: memberId, now: now, tolerance: tolerance);
    // Próximas: atrasadas/adiadas de hoje + próximas 24h.
    final upcoming = await _doses.occurrences(groupId, now, now.add(const Duration(hours: 24)),
        memberId: memberId, now: now, tolerance: tolerance);
    final attention = <String, DoseOccurrence>{};
    for (final d in [...today, ...upcoming]) {
      if (d.state.isPending) attention[d.key] = d;
    }
    final next = attention.values.toList()
      ..sort((a, b) => a.effectiveTime.compareTo(b.effectiveTime));
    return DashboardData(
      medicationCount: overview.length,
      memberCount: memberId == null ? await _members.count(groupId) : 1,
      today: DoseStats.from(today),
      todayDoses: today,
      nextDoses: next.take(5).toList(),
      lowStock: overview.where((o) => o.medication.isLowStock).toList(),
      endingSoon: overview.where((o) => o.isEndingSoon(now, withinDays: endingSoonDays)).toList(),
      week: DoseStats.from(week),
    );
  }

  /// Relatório de [from] até [to] (dias inteiros), opcionalmente de um membro.
  Future<ReportData> report(int groupId,
      {required DateTime from,
      required DateTime to,
      required DateTime now,
      required Duration tolerance,
      int? memberId}) async {
    final start = startOfDay(from);
    var end = endOfDay(to);
    if (end.isAfter(now)) end = now; // relatórios consideram até o momento atual
    final list = start.isAfter(end)
        ? <DoseOccurrence>[]
        : await _doses.occurrences(groupId, start, end,
            memberId: memberId, now: now, tolerance: tolerance);

    final days = <DayStats>[];
    for (var d = start; !d.isAfter(end); d = addDays(d, 1)) {
      days.add(DayStats(d, DoseStats.from(list.where((o) => isSameDay(o.scheduledAt, d)))));
    }

    final byMemberMap = <int, List<DoseOccurrence>>{};
    final byMedMap = <int, List<DoseOccurrence>>{};
    for (final o in list) {
      byMemberMap.putIfAbsent(o.member.id!, () => []).add(o);
      byMedMap.putIfAbsent(o.medication.id!, () => []).add(o);
    }
    final byMember = byMemberMap.values
        .map((l) => MemberStats(l.first.member, DoseStats.from(l)))
        .toList()
      ..sort((a, b) => a.member.name.compareTo(b.member.name));
    final byMedication = byMedMap.values
        .map((l) => MedicationStats(l.first.medication, l.first.member, DoseStats.from(l)))
        .toList()
      ..sort((a, b) => (a.stats.adherence ?? 2).compareTo(b.stats.adherence ?? 2));

    final stock = await _meds.overview(groupId, memberId: memberId, now: now);
    stock.sort((a, b) => _stockRatio(a.medication).compareTo(_stockRatio(b.medication)));

    return ReportData(
      from: start,
      to: end,
      stats: DoseStats.from(list),
      days: days,
      byMember: byMember,
      byMedication: byMedication,
      stock: stock,
    );
  }

  static double _stockRatio(Medication m) =>
      m.stockMinimum <= 0 ? m.stockQuantity : m.stockQuantity / m.stockMinimum;
}
