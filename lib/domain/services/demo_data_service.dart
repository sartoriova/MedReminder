import '../../core/utils/date_utils.dart';
import '../../data/db/app_database.dart';
import '../../data/models/dose_log.dart';
import '../../data/models/dose_schedule.dart';
import '../../data/models/medication.dart';
import '../../data/models/member.dart';
import '../../data/repositories/dose_log_repository.dart';
import '../../data/repositories/medication_repository.dart';
import '../../data/repositories/member_repository.dart';
import 'schedule_generator.dart';

/// Dados fictícios para demonstração (Configurações > Dados de demonstração).
///
/// Todos os membros criados aqui são marcados com `is_demo = 1`. Para removê-los,
/// use "Remover dados de demonstração" nas Configurações: os membros de
/// demonstração são excluídos e, em cascata, seus medicamentos e históricos.
class DemoDataService {
  DemoDataService(this._db, this._members, this._meds, this._logs,
      [this._gen = const ScheduleGenerator()]);

  final AppDatabase _db;
  final MemberRepository _members;
  final MedicationRepository _meds;
  final DoseLogRepository _logs;
  final ScheduleGenerator _gen;

  Future<bool> hasDemoData(int groupId) async =>
      (await _members.list(groupId)).any((m) => m.isDemo);

  Future<void> seed(int groupId, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    final today = dateOnly(t);
    final base = (await _members.count(groupId));

    Future<Member> member(String name, String relation, int offset, DateTime birth) async {
      final m = Member(
        groupId: groupId,
        name: name,
        relation: relation,
        birthDate: birth,
        colorIndex: (base + offset) % 8,
        isDemo: true,
        createdAt: addDays(t, -30),
      );
      final id = await _members.insert(m);
      return m.copyWith(id: id);
    }

    final maria = await member('Maria Silva', 'Mãe', 0, DateTime(1958, 4, 12));
    final joao = await member('João Silva', 'Pai', 1, DateTime(1955, 9, 3));
    final pedro = await member('Pedro Silva', 'Filho', 2, DateTime(2016, 1, 22));

    Future<void> med(
      Member who,
      String name,
      String dosage,
      AdministrationForm form,
      DoseSchedule s, {
      required double stock,
      required double minimum,
      double doseAmount = 1,
      String? instructions,
      int missEvery = 7,
    }) async {
      final tracked = s.copyWith(trackingFrom: dateOnly(s.startDate));
      final m = Medication(
        groupId: groupId,
        memberId: who.id!,
        name: name,
        dosage: dosage,
        form: form,
        instructions: instructions,
        stockQuantity: stock,
        stockMinimum: minimum,
        doseAmount: doseAmount,
        createdAt: tracked.startDate,
        updatedAt: t,
      );
      final id = await _meds.insertWithSchedule(m, tracked);
      // Histórico fictício: doses passadas (até 1h atrás) tomadas, algumas esquecidas.
      final past = _gen.occurrences(tracked, tracked.startDate, t.subtract(const Duration(hours: 1)));
      var i = 0;
      for (final at in past) {
        i++;
        final missed = i % missEvery == 0;
        await _logs.upsert(DoseLog(
          groupId: groupId,
          medicationId: id,
          memberId: who.id!,
          scheduledAt: at,
          status: missed ? DoseStatus.missed : DoseStatus.taken,
          confirmedAt: missed ? null : at.add(Duration(minutes: 3 + (i * 7) % 25)),
          stockDeducted: 0,
          updatedAt: at.add(const Duration(minutes: 30)),
        ));
      }
    }

    await med(
      maria,
      'Paracetamol',
      '500 mg',
      AdministrationForm.comprimido,
      DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [8 * 60, 14 * 60, 20 * 60],
        startDate: addDays(today, -2),
        durationDays: 5,
      ),
      stock: 9,
      minimum: 4,
      instructions: 'Tomar com um copo de água.',
    );
    await med(
      maria,
      'Losartana',
      '50 mg',
      AdministrationForm.comprimido,
      DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [8 * 60],
        startDate: addDays(today, -20),
      ),
      stock: 24,
      minimum: 7,
      missEvery: 9,
    );
    await med(
      joao,
      'Vitamina C',
      '1 g',
      AdministrationForm.comprimido,
      DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [9 * 60],
        startDate: addDays(today, -14),
        durationDays: 30,
      ),
      stock: 5,
      minimum: 5,
      missEvery: 4,
    );
    await med(
      joao,
      'Amoxicilina',
      '500 mg',
      AdministrationForm.capsula,
      DoseSchedule(
        type: FrequencyType.interval,
        timesMinutes: const [7 * 60],
        intervalHours: 8,
        startDate: addDays(today, -5),
        durationDays: 7,
      ),
      stock: 7,
      minimum: 3,
      instructions: 'Não interromper antes do fim do tratamento.',
      missEvery: 6,
    );
    await med(
      pedro,
      'Loratadina',
      '5 ml',
      AdministrationForm.xarope,
      DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [19 * 60],
        startDate: addDays(today, -6),
        durationDays: 10,
      ),
      stock: 60,
      minimum: 15,
      doseAmount: 5,
      missEvery: 5,
    );
    _db.notifyChanged();
  }

  Future<int> removeDemo(int groupId) => _members.deleteDemo(groupId);
}
