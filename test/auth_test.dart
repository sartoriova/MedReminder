import 'package:flutter_test/flutter_test.dart';
import 'package:med_reminder/core/errors/app_exception.dart';
import 'package:med_reminder/data/models/member.dart';
import 'package:med_reminder/data/session/session_store.dart';
import 'package:med_reminder/domain/security/password_hasher.dart';
import 'package:med_reminder/domain/services/auth_service.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  setUp(() async => env = await TestEnv.create());
  tearDown(() => env.dispose());

  group('Cadastro de grupo', () {
    test('cria grupo, inicia sessão e normaliza o login', () async {
      final g = await env.auth.register(
          name: ' Família Silva ', login: ' FamiliaSilva ', password: 'senha123', confirmPassword: 'senha123');
      expect(g.name, 'Família Silva');
      expect(g.login, 'familiasilva');
      expect(await env.session.readToken(), isNotNull);
      expect((await env.auth.restoreSession())?.id, g.id);
    });

    test('senha não é armazenada em texto puro', () async {
      final id = await env.group();
      final row = (await env.db.db.query('groups', where: 'id = ?', whereArgs: [id])).first;
      expect(row.values.whereType<String>().any((v) => v.contains('senha123')), isFalse);
      expect(row['password_salt'], isNotEmpty);
      // Dois grupos com a mesma senha têm hashes diferentes (salt aleatório).
      final id2 = await env.group('outro');
      final row2 = (await env.db.db.query('groups', where: 'id = ?', whereArgs: [id2])).first;
      expect(row2['password_hash'], isNot(row['password_hash']));
    });

    test('login duplicado (sem diferenciar maiúsculas) é rejeitado', () async {
      await env.group('familiasilva');
      expect(
        () => env.auth.register(
            name: 'Outra', login: 'FAMILIASILVA', password: 'senha123', confirmPassword: 'senha123'),
        throwsA(isA<ValidationException>()
            .having((e) => e.fieldErrors['login'], 'login', contains('em uso'))),
      );
    });

    test('valida campos obrigatórios e força da senha', () async {
      try {
        await env.auth.register(name: '', login: 'a b', password: '123', confirmPassword: '321');
        fail('deveria falhar');
      } on ValidationException catch (e) {
        expect(e.fieldErrors.keys, containsAll(['name', 'login', 'password', 'confirm']));
      }
    });
  });

  group('Login e sessão', () {
    test('login correto, senha incorreta e login inexistente', () async {
      await env.group();
      await env.auth.logout();
      final g = await env.auth.login('FamiliaSilva', 'senha123');
      expect(g.login, 'familiasilva');
      expect(() => env.auth.login('familiasilva', 'errada'), throwsA(isA<AuthException>()));
      expect(() => env.auth.login('naoexiste', 'senha123'), throwsA(isA<AuthException>()));
    });

    test('logout encerra a sessão e invalida o token no banco', () async {
      await env.group();
      final token = await env.session.readToken();
      await env.auth.logout();
      expect(await env.auth.restoreSession(), isNull);
      expect(await env.groups.groupIdForSession(PasswordHasher.hashToken(token!)), isNull);
    });

    test('token adulterado não restaura sessão', () async {
      await env.group();
      await env.session.writeToken('token-falso');
      expect(await env.auth.restoreSession(), isNull);
    });

    test('bloqueia temporariamente após 5 tentativas erradas', () async {
      var now = DateTime(2026, 1, 1, 10);
      final auth = AuthService(env.groups, InMemorySessionStore(),
          const PasswordHasher(iterations: 1000, runInIsolate: false),
          clock: () => now);
      await env.group();
      for (var i = 0; i < 5; i++) {
        await expectLater(auth.login('familiasilva', 'x'), throwsA(isA<AuthException>()));
      }
      await expectLater(auth.login('familiasilva', 'senha123'),
          throwsA(isA<AuthException>().having((e) => e.message, 'msg', contains('Aguarde'))));
      now = now.add(AuthService.lockDuration + const Duration(seconds: 1));
      expect((await auth.login('familiasilva', 'senha123')).login, 'familiasilva');
    });

    test('alterar senha exige a senha atual', () async {
      final id = await env.group();
      expect(
          () => env.auth.changePassword(id, current: 'errada', newPassword: 'nova1234', confirm: 'nova1234'),
          throwsA(isA<ValidationException>()));
      await env.auth.changePassword(id, current: 'senha123', newPassword: 'nova1234', confirm: 'nova1234');
      await env.auth.logout();
      expect((await env.auth.login('familiasilva', 'nova1234')).id, id);
    });
  });

  group('Isolamento e exclusão de grupos', () {
    test('um grupo não acessa dados de outro', () async {
      final a = await env.group('grupoa');
      final b = await env.group('grupob');
      final maria = await env.member(a, 'Maria');
      await env.medicationService
          .create(a, env.medDraft(a, maria.id!), env.threeTimes(DateTime(2026, 1, 1)));

      expect(await env.memberService.list(b), isEmpty);
      expect(await env.medicationService.overview(b), isEmpty);
      expect(() => env.memberService.get(b, maria.id!), throwsA(isA<NotFoundException>()));
      // Grupo B não pode editar nem excluir membro do grupo A.
      expect(() => env.memberService.update(b, maria.copyWith(name: 'Hacker')),
          throwsA(isA<NotFoundException>()));
      expect(() => env.memberService.delete(b, maria.id!), throwsA(isA<NotFoundException>()));
      expect((await env.memberService.get(a, maria.id!)).name, 'Maria');
    });

    test('excluir grupo (LGPD) remove todos os dados em cascata', () async {
      final a = await env.group();
      final m = await env.member(a);
      await env.medicationService.create(a, env.medDraft(a, m.id!), env.threeTimes(DateTime(2026, 1, 1)));
      expect(() => env.auth.deleteGroup(a, 'errada'), throwsA(isA<AuthException>()));
      await env.auth.deleteGroup(a, 'senha123');
      for (final table in ['groups', 'members', 'medications', 'dose_schedules', 'sessions']) {
        expect(await env.db.db.query(table), isEmpty, reason: table);
      }
    });

    test('membro sem login: tabela de membros não tem credenciais', () async {
      final a = await env.group();
      final m = await env.memberService.create(a, Member(groupId: a, name: 'João'));
      final row = (await env.db.db.query('members', where: 'id = ?', whereArgs: [m.id])).first;
      expect(row.keys.any((k) => k.contains('password') || k.contains('login')), isFalse);
    });
  });
}
