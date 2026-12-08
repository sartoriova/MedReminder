import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/core/errors/app_exception.dart';
import 'package:med_reminder/data/models/dose_schedule.dart';
import 'package:med_reminder/data/models/medication.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late int g;
  setUp(() async {
    env = await TestEnv.create();
    g = await env.group();
  });
  tearDown(() => env.dispose());

  test('CRUD completo de medicamento com programação', () async {
    final maria = await env.member(g, 'Maria');
    final joao = await env.member(g, 'João');
    final created = await env.medicationService
        .create(g, env.medDraft(g, maria.id!), env.threeTimes(DateTime(2026, 3, 1)));
    expect(created.id, isNotNull);

    final d = await env.medicationService.detail(g, created.id!, now: DateTime(2026, 3, 1, 9));
    expect(d.member.name, 'Maria');
    expect(d.schedule!.timesMinutes, [480, 840, 1200]);
    expect(d.schedule!.endDate, DateTime(2026, 3, 5));
    expect(d.totalDoses, 15);
    expect(d.nextDose, DateTime(2026, 3, 1, 14));

    // Edição: troca dosagem, membro e estoque.
    await env.medicationService.update(
        g, d.medication.copyWith(dosage: '750 mg', memberId: joao.id, stockQuantity: 30),
        schedule: d.schedule);
    final e = await env.medicationService.get(g, created.id!);
    expect(e.dosage, '750 mg');
    expect(e.memberId, joao.id);
    expect(e.stockQuantity, 30);
    final mv = await env.stockService.movements(g, created.id!);
    expect(mv.first.delta, 10); // ajuste registrado

    await env.medicationService.delete(g, created.id!);
    expect(await env.medicationService.overview(g), isEmpty);
    expect(await env.db.db.query('dose_schedules'), isEmpty);
  });

  test('campos obrigatórios são validados', () async {
    final m = await env.member(g);
    final s = env.threeTimes(DateTime(2026, 3, 1));
    Future<void> expectField(Medication med, String field) async {
      try {
        await env.medicationService.create(g, med, s);
        fail('deveria falhar: $field');
      } on ValidationException catch (e) {
        expect(e.fieldErrors.keys, contains(field));
      }
    }

    final base = env.medDraft(g, m.id!);
    await expectField(base.copyWith(name: ' '), 'name');
    await expectField(base.copyWith(dosage: ''), 'dosage');
    await expectField(base.copyWith(form: AdministrationForm.outro), 'formDescription');
    await expectField(base.copyWith(stockQuantity: -1), 'stock');
    await expectField(base.copyWith(doseAmount: 0), 'doseAmount');

    // Programação inválida.
    expect(
        () => env.medicationService.create(g, base, s.copyWith(timesMinutes: [])),
        throwsA(isA<ValidationException>()));
    expect(
        () => env.medicationService.create(
            g, base, s.copyWith(type: FrequencyType.weekdays, weekdays: {})),
        throwsA(isA<ValidationException>()));
    expect(() => env.medicationService.create(g, base, s.copyWith(durationDays: 0)),
        throwsA(isA<ValidationException>()));
    expect(await env.medicationService.overview(g), isEmpty);
  });

  test('medicamento precisa de membro válido do mesmo grupo', () async {
    final outro = await env.group('outrogrupo');
    final estranho = await env.member(outro, 'Estranho');
    final s = env.threeTimes(DateTime(2026, 3, 1));
    // Membro inexistente
    expect(() => env.medicationService.create(g, env.medDraft(g, 9999), s),
        throwsA(isA<ValidationException>()));
    // Membro de outro grupo (serviço)
    expect(() => env.medicationService.create(g, env.medDraft(g, estranho.id!), s),
        throwsA(isA<ValidationException>()));
    // Mesmo contornando o serviço, o banco impede (FK composta membro+grupo).
    expect(
        () => env.meds.insertWithSchedule(env.medDraft(g, estranho.id!), s),
        throwsA(isA<DatabaseException>()));
  });

  test('listagem e busca (sem acento, por remédio ou pessoa)', () async {
    final maria = await env.member(g, 'Maria');
    final joao = await env.member(g, 'João');
    final s = env.threeTimes(DateTime(2026, 3, 1));
    await env.medicationService.create(g, env.medDraft(g, maria.id!, name: 'Paracetamol'), s);
    await env.medicationService.create(g, env.medDraft(g, joao.id!, name: 'Vitamina C'), s);
    await env.medicationService.create(g, env.medDraft(g, joao.id!, name: 'Losartana'), s);

    expect((await env.medicationService.overview(g)).length, 3);
    expect((await env.medicationService.overview(g, query: 'vitamina')).single.medication.name,
        'Vitamina C');
    expect((await env.medicationService.overview(g, query: 'joao')).length, 2);
    expect((await env.medicationService.overview(g, memberId: maria.id)).single.medication.name,
        'Paracetamol');
    final o = (await env.medicationService.overview(g, query: 'para', now: DateTime(2026, 3, 2, 15)))
        .single;
    expect(o.member.name, 'Maria');
    expect(o.nextDose, DateTime(2026, 3, 2, 20));
    expect(o.medication.stockQuantity, 20);
  });
}
