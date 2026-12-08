import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:med_reminder/core/theme/app_theme.dart';
import 'package:med_reminder/core/utils/date_utils.dart';
import 'package:med_reminder/data/models/dose_log.dart';
import 'package:med_reminder/data/models/group.dart';
import 'package:med_reminder/features/history/history_screen.dart';
import 'package:med_reminder/state/auth_controller.dart';
import 'package:med_reminder/state/providers.dart';

import 'helpers.dart';

class _LoggedIn extends AuthController {
  _LoggedIn(this.group);
  final Group group;
  @override
  AuthState build() => AuthState(AuthStatus.authenticated, group);
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  // Regressão: a tela ficava "carregando" para sempre porque a chave do
  // provider mudava a cada reconstrução (usava DateTime.now() com hora).
  testWidgets('histórico carrega e exibe as doses registradas', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    late TestEnv env;
    late Group group;
    await tester.runAsync(() async {
      env = await TestEnv.create();
      final g = await env.group();
      group = (await env.groups.findById(g))!;
      final m = await env.member(g, 'Maria');
      final yesterday = addDays(dateOnly(DateTime.now()), -1);
      final med = await env.medicationService
          .create(g, env.medDraft(g, m.id!), env.threeTimes(yesterday, days: 5));
      await env.doseService.register(
          groupId: g,
          medicationId: med.id!,
          scheduledAt: atMinutes(yesterday, 8 * 60),
          status: DoseStatus.taken,
          now: atMinutes(yesterday, 8 * 60 + 5));
    });

    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        authControllerProvider.overrideWith(() => _LoggedIn(group)),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const HistoryScreen()),
    ));

    // Deixa as consultas ao banco (isolate do sqflite) terminarem.
    for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Paracetamol 500 mg'), findsWidgets);
    expect(find.text('Ontem'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(env.dispose);
  });
}
