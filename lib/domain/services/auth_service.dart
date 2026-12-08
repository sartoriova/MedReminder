import 'package:sqflite/sqflite.dart';

import '../../core/errors/app_exception.dart';
import '../../data/models/group.dart';
import '../../data/repositories/group_repository.dart';
import '../../data/session/session_store.dart';
import '../security/password_hasher.dart';
import 'validators.dart';

/// Autenticação do grupo familiar (login e senha compartilhados).
class AuthService {
  AuthService(this._groups, this._session, this._hasher, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final GroupRepository _groups;
  final SessionStore _session;
  final PasswordHasher _hasher;
  final DateTime Function() _clock;

  // Proteção simples contra tentativas repetidas de senha.
  static const maxAttempts = 5;
  static const lockDuration = Duration(seconds: 30);
  final Map<String, int> _failures = {};
  final Map<String, DateTime> _lockedUntil = {};

  static String normalizeLogin(String login) => login.trim().toLowerCase();

  /// Cria um novo grupo e já inicia a sessão.
  Future<Group> register({
    required String name,
    required String login,
    required String password,
    required String confirmPassword,
  }) async {
    final errors = <String, String>{};
    final e1 = Validators.groupName(name);
    final e2 = Validators.login(login);
    final e3 = Validators.newPassword(password);
    final e4 = Validators.confirmPassword(confirmPassword, password);
    if (e1 != null) errors['name'] = e1;
    if (e2 != null) errors['login'] = e2;
    if (e3 != null) errors['password'] = e3;
    if (e4 != null) errors['confirm'] = e4;
    if (errors.isNotEmpty) throw ValidationException(errors.values.first, fieldErrors: errors);

    final normalized = normalizeLogin(login);
    if (await _groups.loginExists(normalized)) {
      throw const ValidationException('Este login já está em uso. Escolha outro.',
          fieldErrors: {'login': 'Este login já está em uso. Escolha outro.'});
    }
    final h = await _hasher.hash(password);
    final int id;
    try {
      id = await _groups.insert(
        name: name.trim(),
        login: normalized,
        passwordHash: h.hash,
        salt: h.salt,
        iterations: h.iterations,
        now: _clock(),
      );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw const ValidationException('Este login já está em uso. Escolha outro.',
            fieldErrors: {'login': 'Este login já está em uso. Escolha outro.'});
      }
      rethrow;
    }
    await _startSession(id);
    return (await _groups.findById(id))!;
  }

  Future<Group> login(String login, String password) async {
    final normalized = normalizeLogin(login);
    if (normalized.isEmpty || password.isEmpty) {
      throw const AuthException('Informe o login e a senha do grupo.');
    }
    final locked = _lockedUntil[normalized];
    if (locked != null && _clock().isBefore(locked)) {
      final secs = locked.difference(_clock()).inSeconds + 1;
      throw AuthException('Muitas tentativas. Aguarde $secs segundos e tente novamente.');
    }
    final found = await _groups.findWithCredentialsByLogin(normalized);
    final ok = found != null &&
        await _hasher.verify(password,
            hash: found.$2.passwordHash, salt: found.$2.salt, iterations: found.$2.iterations);
    if (!ok) {
      final n = (_failures[normalized] ?? 0) + 1;
      _failures[normalized] = n;
      if (n >= maxAttempts) {
        _failures.remove(normalized);
        _lockedUntil[normalized] = _clock().add(lockDuration);
      }
      throw const AuthException('Login ou senha incorretos.');
    }
    _failures.remove(normalized);
    _lockedUntil.remove(normalized);
    await _startSession(found.$1.id);
    return found.$1;
  }

  /// Recupera a sessão salva no aparelho, se ainda válida.
  Future<Group?> restoreSession() async {
    final token = await _session.readToken();
    if (token == null) return null;
    final groupId = await _groups.groupIdForSession(PasswordHasher.hashToken(token));
    if (groupId == null) {
      await _session.clear();
      return null;
    }
    return _groups.findById(groupId);
  }

  Future<void> logout() async {
    final token = await _session.readToken();
    if (token != null) await _groups.deleteSession(PasswordHasher.hashToken(token));
    await _session.clear();
  }

  Future<void> changePassword(int groupId,
      {required String current, required String newPassword, required String confirm}) async {
    final creds = await _groups.credentials(groupId);
    if (creds == null) throw const NotFoundException('Grupo não encontrado.');
    final ok = await _hasher.verify(current,
        hash: creds.passwordHash, salt: creds.salt, iterations: creds.iterations);
    if (!ok) {
      throw const ValidationException('A senha atual está incorreta.',
          fieldErrors: {'current': 'A senha atual está incorreta.'});
    }
    final e1 = Validators.newPassword(newPassword);
    if (e1 != null) throw ValidationException(e1, fieldErrors: {'password': e1});
    final e2 = Validators.confirmPassword(confirm, newPassword);
    if (e2 != null) throw ValidationException(e2, fieldErrors: {'confirm': e2});
    final h = await _hasher.hash(newPassword);
    await _groups.updatePassword(groupId, hash: h.hash, salt: h.salt, iterations: h.iterations);
    // Encerra sessões em outros aparelhos, mantendo a atual.
    final token = await _session.readToken();
    if (token != null) {
      await _groups.deleteSessionsExcept(groupId, PasswordHasher.hashToken(token));
    }
  }

  Future<Group> renameGroup(int groupId, String name) async {
    final e = Validators.groupName(name);
    if (e != null) throw ValidationException(e, fieldErrors: {'name': e});
    await _groups.updateName(groupId, name.trim());
    return (await _groups.findById(groupId))!;
  }

  /// Exclui definitivamente o grupo e todos os dados (direito de eliminação - LGPD).
  Future<void> deleteGroup(int groupId, String password) async {
    final creds = await _groups.credentials(groupId);
    if (creds == null) throw const NotFoundException('Grupo não encontrado.');
    final ok = await _hasher.verify(password,
        hash: creds.passwordHash, salt: creds.salt, iterations: creds.iterations);
    if (!ok) throw const AuthException('Senha incorreta.');
    await _groups.delete(groupId);
    await _session.clear();
  }

  Future<void> _startSession(int groupId) async {
    final token = PasswordHasher.newSessionToken();
    await _groups.createSession(PasswordHasher.hashToken(token), groupId);
    await _session.writeToken(token);
  }
}
