import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/core/errors/app_exception.dart';
import 'package:med_reminder/data/models/dose_log.dart';
import 'package:med_reminder/data/models/member.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late int g;
  setUp(() async {
    env = await TestEnv.create();
    g = await env.group();
  });
  tearDown(() => env.dispose());

  test('cadastra, consulta, edita e remove membros', () async {
    final maria = await env.memberService.create(
        g, Member(groupId: g, name: 'Maria Silva', relation: 'Mãe', birthDate: DateTime(1958, 4, 12)));
    await env.member(g, 'João');
    await env.member(g, 'Pedro');
    expect((await env.memberService.list(g)).map((m) => m.name), ['João', 'Maria Silva', 'Pedro']);

    await env.memberService.update(g, maria.copyWith(name: 'Maria S. Souza', relation: 'Avó'));
    final edited = await env.memberService.get(g, maria.id!);
    expect(edited.name, 'Maria S. Souza');
    expect(edited.relation, 'Avó');
    expect(edited.birthDate, DateTime(1958, 4, 12));

    await env.memberService.delete(g, maria.id!);
    expect((await env.memberService.list(g)).length, 2);
  });

  test('valida nome obrigatório e data de nascimento futura', () async {
    expect(() => env.memberService.create(g, Member(groupId: g, name: '  ')),
        throwsA(isA<ValidationException>()));
    expect(
        () => env.memberService.create(
            g, Member(groupId: g, name: 'Ana', birthDate: DateTime.now().add(const Duration(days: 3)))),
        throwsA(isA<ValidationException>()
            .having((e) => e.fieldErrors.keys, 'campos', contains('birthDate'))));
  });

  test('remover membro remove seus medicamentos e histórico (cascata)', () async {
    final m = await env.member(g);
    final med = await env.medicationService
        .create(g, env.medDraft(g, m.id!), env.threeTimes(DateTime(2026, 1, 1)));
    await env.doseService.register(
        groupId: g,
        medicationId: med.id!,
        scheduledAt: DateTime(2026, 1, 1, 8),
        status: DoseStatus.taken,
        now: DateTime(2026, 1, 1, 8, 5));
    expect(await env.memberService.medicationCount(g, m.id!), 1);
    await env.memberService.delete(g, m.id!);
    expect(await env.db.db.query('medications'), isEmpty);
    expect(await env.db.db.query('dose_logs'), isEmpty);
    expect(await env.db.db.query('dose_schedules'), isEmpty);
  });
}
