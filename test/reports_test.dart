import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/data/models/dose_log.dart';
import 'package:med_reminder/data/models/dose_schedule.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late int g;
  setUp(() async {
    env = await TestEnv.create();
    g = await env.group();
  });
  tearDown(() => env.dispose());

  test('dashboard e relatório com adesão, por membro e estoque', () async {
    final maria = await env.member(g, 'Maria');
    final joao = await env.member(g, 'João');
    final start = DateTime(2026, 3, 8);
    final para = await env.medicationService
        .create(g, env.medDraft(g, maria.id!, stock: 20, minimum: 5), env.threeTimes(start, days: 3));
    final vit = await env.medicationService.create(
        g,
        env.medDraft(g, joao.id!, name: 'Vitamina C', stock: 5, minimum: 5),
        DoseSchedule(
            type: FrequencyType.fixedTimes,
            timesMinutes: const [9 * 60],
            startDate: start,
            durationDays: 30,
            trackingFrom: start));
    Future<void> reg(int medId, DateTime at, DoseStatus s) => env.doseService
        .register(groupId: g, medicationId: medId, scheduledAt: at, status: s, now: at);

    // Dia 8: Maria toma 3/3; João esquece.
    for (final h in [8, 14, 20]) {
      await reg(para.id!, DateTime(2026, 3, 8, h), DoseStatus.taken);
    }
    await reg(vit.id!, DateTime(2026, 3, 8, 9), DoseStatus.missed);
    // Dia 9: Maria toma 2, esquece 1; João toma.
    await reg(para.id!, DateTime(2026, 3, 9, 8), DoseStatus.taken);
    await reg(para.id!, DateTime(2026, 3, 9, 14), DoseStatus.missed);
    await reg(para.id!, DateTime(2026, 3, 9, 20), DoseStatus.taken);
    await reg(vit.id!, DateTime(2026, 3, 9, 9), DoseStatus.taken);

    // Dia 10 às 10h30: Paracetamol 08 tomado; 14 e 20 pendentes; Vitamina 09 atrasada.
    final now = DateTime(2026, 3, 10, 10, 30);
    await reg(para.id!, DateTime(2026, 3, 10, 8), DoseStatus.taken);

    final dash = await env.reportService
        .dashboard(g, now: now, tolerance: const Duration(hours: 3), endingSoonDays: 3);
    expect(dash.medicationCount, 2);
    expect(dash.memberCount, 2);
    expect(dash.today.total, 4);
    expect(dash.today.taken, 1);
    expect(dash.today.pending, 3);
    expect(dash.today.missed, 0);
    expect(dash.lowStock.map((o) => o.medication.name), ['Vitamina C']); // 5 -> 4 após dose
    expect(dash.endingSoon.map((o) => o.medication.name), ['Paracetamol']); // termina dia 10
    expect(dash.nextDoses.first.medication.name, 'Vitamina C'); // atrasada vem primeiro

    final r = await env.reportService.report(g,
        from: DateTime(2026, 3, 8), to: now, now: now, tolerance: const Duration(hours: 3));
    expect(r.days.length, 3);
    expect(r.stats.taken, 7);
    expect(r.stats.missed, 2);
    expect(r.stats.adherence, closeTo(7 / 9, 1e-9));
    expect(r.days[0].stats.taken, 3);
    expect(r.days[0].stats.missed, 1);
    final byName = {for (final m in r.byMember) m.member.name: m.stats};
    expect(byName['Maria']!.adherence, closeTo(6 / 7, 1e-9));
    expect(byName['João']!.adherence, closeTo(1 / 2, 1e-9));
    expect(r.stock.first.medication.name, 'Vitamina C'); // pior situação primeiro

    final soMaria = await env.reportService.report(g,
        from: DateTime(2026, 3, 8), to: now, now: now, tolerance: const Duration(hours: 3), memberId: maria.id);
    expect(soMaria.byMember.single.member.name, 'Maria');
    expect(soMaria.stats.taken, 6);
  });
}
