import '../../core/errors/app_exception.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/dose_occurrence.dart';
import '../../data/models/dose_schedule.dart';
import '../../data/models/medication.dart';
import '../../data/models/member.dart';
import '../../data/repositories/medication_repository.dart';
import '../../data/repositories/member_repository.dart';
import 'schedule_generator.dart';
import 'validators.dart';

/// Detalhes completos de um medicamento.
class MedicationDetail {
  const MedicationDetail({
    required this.medication,
    required this.member,
    required this.schedule,
    required this.nextDose,
    required this.totalDoses,
  });

  final Medication medication;
  final Member member;
  final DoseSchedule? schedule;
  final DateTime? nextDose;
  final int? totalDoses;
}

/// CRUD de medicamentos, sempre vinculados a um membro do mesmo grupo.
class MedicationService {
  MedicationService(this._meds, this._members, [this._gen = const ScheduleGenerator()]);

  final MedicationRepository _meds;
  final MemberRepository _members;
  final ScheduleGenerator _gen;

  Future<Medication> create(int groupId, Medication draft, DoseSchedule schedule) async {
    final med = draft.groupId == groupId
        ? draft
        : throw const BusinessRuleException('Medicamento de outro grupo.');
    Validators.validateMedication(med);
    Validators.validateSchedule(schedule);
    await _ensureMember(groupId, med.memberId);
    final now = DateTime.now();
    final toSave = med.copyWith(updatedAt: now);
    final tracked = schedule.trackingFrom == null
        ? schedule.copyWith(trackingFrom: startOfDay(now))
        : schedule;
    final id = await _meds.insertWithSchedule(toSave, tracked);
    return toSave.copyWith(id: id);
  }

  Future<Medication> update(int groupId, Medication med, {DoseSchedule? schedule}) async {
    if (med.id == null || med.groupId != groupId) {
      throw const NotFoundException('Medicamento não encontrado.');
    }
    await get(groupId, med.id!);
    Validators.validateMedication(med);
    if (schedule != null) Validators.validateSchedule(schedule);
    await _ensureMember(groupId, med.memberId);
    final toSave = med.copyWith(updatedAt: DateTime.now());
    final tracked = schedule == null ? null : await _withTracking(med.id!, schedule);
    await _meds.updateWithSchedule(toSave, tracked);
    return toSave;
  }

  Future<void> updateSchedule(int groupId, int medicationId, DoseSchedule schedule) async {
    await get(groupId, medicationId);
    Validators.validateSchedule(schedule);
    await _meds.upsertSchedule(medicationId, await _withTracking(medicationId, schedule));
  }

  /// Mantém o início do acompanhamento se a regra não mudou; caso contrário,
  /// passa a acompanhar a nova regra a partir de agora (o passado fica como
  /// está registrado no histórico).
  Future<DoseSchedule> _withTracking(int medicationId, DoseSchedule s) async {
    final old = await _meds.schedule(medicationId);
    if (old == null) return s.copyWith(trackingFrom: startOfDay(DateTime.now()));
    if (old.sameRuleAs(s)) {
      return s.copyWith(id: old.id, trackingFrom: old.trackingFrom ?? startOfDay(DateTime.now()));
    }
    return s.copyWith(id: old.id, trackingFrom: DateTime.now());
  }

  Future<void> delete(int groupId, int id) async {
    final n = await _meds.delete(groupId, id);
    if (n == 0) throw const NotFoundException('Medicamento não encontrado.');
  }

  Future<Medication> get(int groupId, int id) async {
    final m = await _meds.find(groupId, id);
    if (m == null) throw const NotFoundException('Medicamento não encontrado.');
    return m;
  }

  Future<MedicationDetail> detail(int groupId, int id, {DateTime? now}) async {
    final med = await get(groupId, id);
    final member = await _members.find(groupId, med.memberId);
    if (member == null) throw const NotFoundException('Membro não encontrado.');
    final schedule = await _meds.schedule(id);
    return MedicationDetail(
      medication: med,
      member: member,
      schedule: schedule,
      nextDose: schedule == null ? null : _gen.next(schedule, now ?? DateTime.now()),
      totalDoses: schedule == null ? null : _gen.totalDoses(schedule),
    );
  }

  /// Lista para a tela de medicamentos, com busca por nome do medicamento,
  /// dosagem ou nome do membro (sem diferenciar acentos/maiúsculas).
  Future<List<MedicationOverview>> overview(int groupId,
      {String query = '', int? memberId, DateTime? now}) async {
    final t = now ?? DateTime.now();
    final members = {for (final m in await _members.list(groupId)) m.id!: m};
    final schedules = await _meds.schedulesForGroup(groupId);
    final meds = await _meds.list(groupId, memberId: memberId);
    final q = normalizeSearch(query);
    final result = <MedicationOverview>[];
    for (final med in meds) {
      final member = members[med.memberId];
      if (member == null) continue;
      if (q.isNotEmpty) {
        final hay = normalizeSearch('${med.name} ${med.dosage} ${member.name} ${med.formLabel}');
        if (!q.split(' ').every(hay.contains)) continue;
      }
      final s = schedules[med.id];
      result.add(MedicationOverview(
        medication: med,
        member: member,
        schedule: s,
        nextDose: s == null ? null : _gen.next(s, t),
      ));
    }
    return result;
  }

  Future<void> _ensureMember(int groupId, int memberId) async {
    final m = await _members.find(groupId, memberId);
    if (m == null) {
      throw const ValidationException('Escolha um membro válido do grupo.',
          fieldErrors: {'member': 'Escolha um membro válido do grupo.'});
    }
  }
}

/// Minúsculas e sem acentos, para busca.
String normalizeSearch(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = s.toLowerCase().trim();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}
