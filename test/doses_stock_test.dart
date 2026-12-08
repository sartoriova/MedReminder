import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/core/errors/app_exception.dart';
import 'package:med_reminder/data/models/dose_log.dart';
import 'package:med_reminder/data/models/dose_occurrence.dart';
import 'package:med_reminder/data/models/medication.dart';
import 'package:med_reminder/data/models/stock_movement.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late int g;
  late Medication med;
  final day = DateTime(2026, 3, 10);
  final dose8 = DateTime(2026, 3, 10, 8);
  const tol = Duration(hours: 3);

  setUp(() async {
    env = await TestEnv.create();
    g = await env.group();
    final m = await env.member(g);
    med = await env.medicationService
        .create(g, env.medDraft(g, m.id!, stock: 6, minimum: 4), env.threeTimes(day));
  });
  tearDown(() => env.dispose());

  Future<double> stock() async => (await env.medicationService.get(g, med.id!)).stockQuantity;

  Future<DoseLog?> log(DateTime at) => env.logs.find(g, med.id!, at);

  Future<void> reg(DateTime at, DoseStatus s, {DateTime? now}) => env.doseService.register(
      groupId: g, medicationId: med.id!, scheduledAt: at, status: s, now: now ?? at.add(const Duration(minutes: 5)));

  test('dose tomada desconta estoque e registra horário de confirmação', () async {
    await reg(dose8, DoseStatus.taken, now: DateTime(2026, 3, 10, 8, 12));
    final l = (await log(dose8))!;
    expect(l.status, DoseStatus.taken);
    expect(l.confirmedAt, DateTime(2026, 3, 10, 8, 12));
    expect(l.scheduledAt, dose8);
    expect(l.memberId, med.memberId);
    expect(await stock(), 5);
    final mv = await env.stockService.movements(g, med.id!);
    expect(mv.first.reason, StockReason.dose);
    expect(mv.first.delta, -1);
  });

  test('adiada e esquecida NÃO descontam estoque', () async {
    await reg(dose8, DoseStatus.postponed);
    expect(await stock(), 6);
    final p = (await log(dose8))!;
    expect(p.status, DoseStatus.postponed);
    expect(p.postponedUntil, DateTime(2026, 3, 10, 8, 20)); // 5 min + 15 de adiamento
    expect(p.confirmedAt, isNull);

    await reg(DateTime(2026, 3, 10, 14), DoseStatus.missed);
    expect(await stock(), 6);
  });

  test('dose adiada só conta como tomada após confirmação', () async {
    await reg(dose8, DoseStatus.postponed);
    var occ = await env.doseService
        .occurrences(g, day, DateTime(2026, 3, 10, 23, 59), now: DateTime(2026, 3, 10, 8, 10), tolerance: tol);
    expect(occ.first.state, OccurrenceState.postponed);
    expect(occ.first.state, isNot(OccurrenceState.taken));
    await reg(dose8, DoseStatus.taken, now: DateTime(2026, 3, 10, 8, 25));
    occ = await env.doseService
        .occurrences(g, day, DateTime(2026, 3, 10, 23, 59), now: DateTime(2026, 3, 10, 8, 30), tolerance: tol);
    expect(occ.first.state, OccurrenceState.taken);
    expect(await stock(), 5);
  });

  test('alterar de tomada para esquecida devolve o estoque; sem desconto duplo', () async {
    await reg(dose8, DoseStatus.taken);
    await reg(dose8, DoseStatus.taken); // repetir não desconta de novo
    expect(await stock(), 5);
    await reg(dose8, DoseStatus.missed);
    expect(await stock(), 6);
    expect((await log(dose8))!.status, DoseStatus.missed);
  });

  test('desfazer registro devolve estoque e remove o registro', () async {
    await reg(dose8, DoseStatus.taken);
    await env.doseService.undo(g, med.id!, dose8);
    expect(await log(dose8), isNull);
    expect(await stock(), 6);
  });

  test('alerta quando o estoque atinge o limite mínimo (uma vez)', () async {
    final r1 = await env.doseService.register(
        groupId: g, medicationId: med.id!, scheduledAt: dose8, status: DoseStatus.taken, now: dose8);
    expect(r1.lowStockReached, isFalse); // 6 -> 5
    final r2 = await env.doseService.register(
        groupId: g,
        medicationId: med.id!,
        scheduledAt: DateTime(2026, 3, 10, 14),
        status: DoseStatus.taken,
        now: DateTime(2026, 3, 10, 14));
    expect(r2.lowStockReached, isTrue); // 5 -> 4 (= mínimo)
    expect(r2.medication.isLowStock, isTrue);
    final r3 = await env.doseService.register(
        groupId: g,
        medicationId: med.id!,
        scheduledAt: DateTime(2026, 3, 10, 20),
        status: DoseStatus.taken,
        now: DateTime(2026, 3, 10, 20));
    expect(r3.lowStockReached, isFalse); // já estava baixo
    expect((await env.stockService.lowStock(g)).single.id, med.id);
  });

  test('estoque nunca fica negativo', () async {
    await env.stockService.setQuantity(g, med.id!, 0.5);
    final r = await env.doseService.register(
        groupId: g, medicationId: med.id!, scheduledAt: dose8, status: DoseStatus.taken, now: dose8);
    expect(r.medication.stockQuantity, 0);
    expect((await log(dose8))!.stockDeducted, 0.5);
    await reg(dose8, DoseStatus.missed);
    expect(await stock(), 0.5);
  });

  test('não registra horário fora do cronograma nem dose muito no futuro', () async {
    expect(() => reg(DateTime(2026, 3, 10, 9), DoseStatus.taken),
        throwsA(isA<BusinessRuleException>()));
    expect(
        () => env.doseService.register(
            groupId: g,
            medicationId: med.id!,
            scheduledAt: DateTime(2026, 3, 11, 8),
            status: DoseStatus.taken,
            now: DateTime(2026, 3, 10, 8)),
        throwsA(isA<BusinessRuleException>()));
    // Outro grupo não consegue registrar dose deste medicamento.
    final outro = await env.group('outro');
    expect(
        () => env.doseService.register(
            groupId: outro, medicationId: med.id!, scheduledAt: dose8, status: DoseStatus.taken, now: dose8),
        throwsA(isA<NotFoundException>()));
  });

  test('estados calculados e marcação automática de esquecidas', () async {
    final now = DateTime(2026, 3, 10, 15);
    final occ = await env.doseService
        .occurrences(g, day, DateTime(2026, 3, 10, 23, 59), now: now, tolerance: tol);
    // 08:00 passou da tolerância (3h) -> esquecida; 14:00 dentro -> atrasada.
    expect(occ[0].state, OccurrenceState.missed);
    expect(occ[1].state, OccurrenceState.overdue);
    expect(occ[2].state, OccurrenceState.upcoming);

    final n = await env.doseService.reconcileMissed(g, now: now, tolerance: tol);
    expect(n, 1);
    final l = (await log(dose8))!;
    expect(l.status, DoseStatus.missed);
    expect(l.automatic, isTrue);
    expect(await stock(), 6);
    // Idempotente.
    expect(await env.doseService.reconcileMissed(g, now: now, tolerance: tol), 0);
  });

  test('adiada não confirmada vira esquecida após a tolerância', () async {
    await reg(dose8, DoseStatus.postponed, now: DateTime(2026, 3, 10, 8, 5));
    await env.doseService.reconcileMissed(g, now: DateTime(2026, 3, 10, 10), tolerance: tol);
    expect((await log(dose8))!.status, DoseStatus.postponed);
    await env.doseService.reconcileMissed(g, now: DateTime(2026, 3, 10, 12), tolerance: tol);
    expect((await log(dose8))!.status, DoseStatus.missed);
  });

  test('doses antes do início do acompanhamento não viram esquecidas', () async {
    final m2 = await env.member(g, 'João');
    // Tratamento iniciado dias antes do cadastro (tracking_from = hoje).
    final created = await env.medicationService.create(
        g, env.medDraft(g, m2.id!, name: 'Antigo'),
        env.threeTimes(DateTime(2020, 1, 1), days: null).copyWith(trackingFrom: DateTime(2026, 3, 10)));
    final occ = await env.doseService.occurrences(g, DateTime(2026, 3, 1), DateTime(2026, 3, 10, 23, 59),
        medicationId: created.id, now: DateTime(2026, 3, 10, 9), tolerance: tol);
    expect(occ.every((o) => !o.scheduledAt.isBefore(DateTime(2026, 3, 10))), isTrue);
  });

  test('controle de estoque: repor, corrigir, mínimo e validações', () async {
    final r = await env.stockService.restock(g, med.id!, 30, note: 'Farmácia');
    expect(r.medication.stockQuantity, 36);
    await env.stockService.setQuantity(g, med.id!, 12);
    await env.stockService.setMinimum(g, med.id!, 15);
    final m = await env.medicationService.get(g, med.id!);
    expect(m.stockQuantity, 12);
    expect(m.isLowStock, isTrue);
    expect(() => env.stockService.restock(g, med.id!, 0), throwsA(isA<ValidationException>()));
    expect(() => env.stockService.setQuantity(g, med.id!, -1), throwsA(isA<ValidationException>()));
    expect(() => env.stockService.setMinimum(g, med.id!, -1), throwsA(isA<ValidationException>()));
    final mv = await env.stockService.movements(g, med.id!);
    expect(mv.map((x) => x.reason).take(2), [StockReason.adjustment, StockReason.restock]);
    expect(mv.firstWhere((x) => x.reason == StockReason.restock).note, 'Farmácia');
  });

  test('histórico: consulta de 90 dias com muitos registros em menos de 2s', () async {
    // ~3 anos de doses (3/dia) para 1 medicamento + consulta de 90 dias.
    final batch = env.db.db.batch();
    final start = DateTime(2023, 1, 1);
    var count = 0;
    for (var d = 0; d < 365 * 3; d++) {
      for (final h in [8, 14, 20]) {
        final at = DateTime(start.year, start.month, start.day + d, h);
        batch.insert('dose_logs', {
          'group_id': g,
          'medication_id': med.id,
          'member_id': med.memberId,
          'scheduled_at': at.toIso8601String().substring(0, 19),
          'status': d % 5 == 0 ? 'missed' : 'taken',
          'automatic': 0,
          'stock_deducted': 0,
          'created_at': '2026-01-01T00:00:00',
          'updated_at': '2026-01-01T00:00:00',
        });
        count++;
      }
    }
    await batch.commit(noResult: true);
    expect(count, greaterThan(3000));
    final sw = Stopwatch()..start();
    final logs = await env.logs.range(g, DateTime(2025, 6, 1), DateTime(2025, 8, 29, 23, 59));
    final occ = await env.doseService.occurrences(g, DateTime(2025, 6, 1), DateTime(2025, 8, 29, 23, 59),
        now: DateTime(2026, 3, 10), tolerance: tol);
    sw.stop();
    expect(logs.length, 90 * 3);
    expect(occ.length, 90 * 3);
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
