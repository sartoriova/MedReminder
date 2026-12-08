import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/group.dart';
import 'providers.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState(this.status, [this.group]);
  const AuthState.unknown() : this(AuthStatus.unknown);
  const AuthState.unauthenticated() : this(AuthStatus.unauthenticated);

  final AuthStatus status;
  final Group? group;

  bool get isAuthenticated => status == AuthStatus.authenticated && group != null;
}

/// Estado da sessão do grupo (login, cadastro, restauração e saída).
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState.unknown();

  /// Restaura a sessão salva (chamado na splash screen).
  Future<void> restore() async {
    try {
      final group = await ref.read(authServiceProvider).restoreSession();
      if (group == null) {
        state = const AuthState.unauthenticated();
        return;
      }
      state = AuthState(AuthStatus.authenticated, group);
      await _afterSignIn(group.id);
    } catch (_) {
      state = const AuthState.unauthenticated();
    }
  }

  Future<void> login(String login, String password) async {
    final group = await ref.read(authServiceProvider).login(login, password);
    state = AuthState(AuthStatus.authenticated, group);
    await _afterSignIn(group.id);
  }

  Future<void> register({
    required String name,
    required String login,
    required String password,
    required String confirmPassword,
  }) async {
    final group = await ref.read(authServiceProvider).register(
        name: name, login: login, password: password, confirmPassword: confirmPassword);
    state = AuthState(AuthStatus.authenticated, group);
    await _afterSignIn(group.id);
  }

  Future<void> logout() async {
    try {
      await ref.read(reminderServiceProvider).clearAll();
    } catch (_) {}
    await ref.read(authServiceProvider).logout();
    state = const AuthState.unauthenticated();
  }

  /// Após excluir o grupo (LGPD), limpa tudo e volta ao início.
  Future<void> deleteGroup(String password) async {
    final id = state.group?.id;
    if (id == null) return;
    await ref.read(authServiceProvider).deleteGroup(id, password);
    try {
      await ref.read(reminderServiceProvider).clearAll();
    } catch (_) {}
    state = const AuthState.unauthenticated();
  }

  void updateGroup(Group g) {
    if (state.isAuthenticated) state = AuthState(AuthStatus.authenticated, g);
  }

  Future<void> _afterSignIn(int groupId) async {
    try {
      final settings = await ref.read(settingsServiceProvider).load(groupId);
      await ref.read(doseServiceProvider).reconcileMissed(groupId,
          now: ref.read(clockProvider)(), tolerance: settings.missedTolerance);
      await ref.read(reminderServiceProvider).resync(groupId);
    } catch (_) {
      // Notificações indisponíveis não impedem o uso do app.
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
