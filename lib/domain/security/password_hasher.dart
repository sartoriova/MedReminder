import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Resultado do hash de uma senha.
class PasswordHash {
  const PasswordHash({required this.hash, required this.salt, required this.iterations});
  final String hash;
  final String salt;
  final int iterations;
}

/// Hash de senha com PBKDF2-HMAC-SHA256 + salt aleatório de 16 bytes.
///
/// A senha nunca é armazenada; apenas o hash, o salt e o número de iterações
/// (o que permite aumentar o custo no futuro sem invalidar senhas antigas).
class PasswordHasher {
  const PasswordHasher({this.iterations = defaultIterations, this.runInIsolate = true});

  /// Custo padrão; calculado em um isolate para não travar a interface.
  static const defaultIterations = 60000;
  static const _keyLength = 32;

  final int iterations;
  final bool runInIsolate;

  Future<PasswordHash> hash(String password) async {
    final salt = _randomBytes(16);
    final derived = await _derive(password, salt, iterations);
    return PasswordHash(
      hash: base64Encode(derived),
      salt: base64Encode(salt),
      iterations: iterations,
    );
  }

  Future<bool> verify(String password,
      {required String hash, required String salt, required int iterations}) async {
    final derived = await _derive(password, base64Decode(salt), iterations);
    return _constantTimeEquals(derived, base64Decode(hash));
  }

  Future<Uint8List> _derive(String password, List<int> salt, int iterations) {
    if (!runInIsolate) return Future.value(pbkdf2(password, salt, iterations, _keyLength));
    return Isolate.run(() => pbkdf2(password, salt, iterations, _keyLength));
  }

  static Uint8List _randomBytes(int n) {
    final rnd = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => rnd.nextInt(256)));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Token aleatório para a sessão.
  static String newSessionToken() => base64UrlEncode(_randomBytes(32));

  /// Hash SHA-256 do token de sessão (o banco guarda apenas o hash).
  static String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();
}

/// PBKDF2 (RFC 8018) com HMAC-SHA256.
Uint8List pbkdf2(String password, List<int> salt, int iterations, int keyLength) {
  final hmac = Hmac(sha256, utf8.encode(password));
  const hLen = 32;
  final blocks = (keyLength / hLen).ceil();
  final out = BytesBuilder();
  for (var i = 1; i <= blocks; i++) {
    final blockIndex = [(i >> 24) & 0xff, (i >> 16) & 0xff, (i >> 8) & 0xff, i & 0xff];
    var u = hmac.convert([...salt, ...blockIndex]).bytes;
    final t = Uint8List.fromList(u);
    for (var j = 1; j < iterations; j++) {
      u = hmac.convert(u).bytes;
      for (var k = 0; k < t.length; k++) {
        t[k] ^= u[k];
      }
    }
    out.add(t);
  }
  return Uint8List.fromList(out.toBytes().sublist(0, keyLength));
}
