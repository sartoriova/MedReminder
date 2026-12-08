import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema.dart';

/// Ponto único de acesso ao SQLite.
///
/// Também expõe [changes], um fluxo que avisa a interface sempre que algum dado
/// é alterado, permitindo atualização imediata das telas.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;
  final _changes = StreamController<int>.broadcast();
  int _revision = 0;

  static const fileName = 'medreminder.db';

  /// Abre (ou cria) o banco. Em testes, passe [factory] e [path] (ex.: em memória).
  static Future<AppDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: kSchemaVersion,
        onConfigure: (db) async {
          // Integridade referencial é desligada por padrão no SQLite.
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final sql in kCreateStatements) {
            batch.execute(sql);
          }
          await batch.commit(noResult: true);
        },
        // Futuras versões do esquema devem adicionar migrações incrementais aqui.
        onUpgrade: (db, from, to) async {},
      ),
    );
    return AppDatabase._(db);
  }

  Stream<int> get changes => _changes.stream;
  int get revision => _revision;

  /// Avisa os ouvintes que dados mudaram.
  void notifyChanged() {
    _revision++;
    if (!_changes.isClosed) _changes.add(_revision);
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) =>
      db.transaction(action);

  Future<void> close() async {
    await _changes.close();
    await db.close();
  }
}
