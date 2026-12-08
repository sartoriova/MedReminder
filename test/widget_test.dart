import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/core/theme/app_theme.dart';
import 'package:med_reminder/features/auth/login_screen.dart';
import 'package:med_reminder/features/auth/register_screen.dart';

Widget _wrap(Widget child) =>
    ProviderScope(child: MaterialApp(theme: AppTheme.light(), home: child));

void main() {
  testWidgets('login mostra mensagens claras quando os campos estão vazios', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Informe o login do grupo.'), findsOneWidget);
    expect(find.text('Informe a senha.'), findsOneWidget);
  });

  testWidgets('cadastro de grupo valida campos obrigatórios e senha', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const RegisterScreen()));
    await tester.enterText(find.byType(TextFormField).at(1), 'login com espaço');
    await tester.enterText(find.byType(TextFormField).at(2), 'abc');
    await tester.enterText(find.byType(TextFormField).at(3), 'xyz');
    await tester.tap(find.text('Criar grupo'));
    await tester.pump();
    expect(find.text('Informe o nome do grupo.'), findsOneWidget);
    expect(find.textContaining('sem espaços'), findsOneWidget);
    expect(find.text('A senha deve ter pelo menos 8 caracteres.'), findsOneWidget);
    expect(find.text('As senhas não são iguais.'), findsOneWidget);
  });
}
