import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/data/models/dose_log.dart';
import 'package:path/path.dart' as p;

import 'helpers.dart';

void main() {
  test('dados e sessão continuam disponíveis após fechar e reabrir o app', () async {
    final dir = await Directory.systemTemp.createTemp('medreminder_test');
    final path = p.join(dir.path, 'medreminder.db');

    var env = await TestEnv.create(path: path);
    final g = await env.group();
    final m = await env.member(g, 'Maria');
    final med = await env.medicationService
        .create(g, env.medDraft(g, m.id!), env.threeTimes(DateTime(2026, 3, 10)));
    await env.doseService.register(
        groupId: g,
        medicationId: med.id!,
        scheduledAt: DateTime(2026, 3, 10, 8),
        status: DoseStatus.taken,
        now: DateTime(2026, 3, 10, 8, 3));
    final token = await env.session.readToken();
    await env.dispose(); // "fecha o app"

    env = await TestEnv.create(path: path); // "abre o app"
    await env.session.writeToken(token!); // armazenamento seguro sobrevive ao fechamento
    final restored = await env.auth.restoreSession();
    expect(restored?.id, g);
    expect((await env.memberService.list(g)).single.name, 'Maria');
    final o = (await env.medicationService.overview(g)).single;
    expect(o.medication.stockQuantity, 19);
    expect(o.schedule!.timesMinutes, [480, 840, 1200]);
    final log = await env.logs.find(g, med.id!, DateTime(2026, 3, 10, 8));
    expect(log!.confirmedAt, DateTime(2026, 3, 10, 8, 3));
    await env.dispose();
    await dir.delete(recursive: true);
  });
}
