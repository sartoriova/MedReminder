import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_utils.dart';
import '../data/db/app_database.dart';
import '../data/models/dose_occurrence.dart';
import '../data/models/dose_log.dart';
import '../data/models/member.dart';
import '../data/models/stock_movement.dart';
import '../data/repositories/dose_log_repository.dart';
import '../data/repositories/group_repository.dart';
import '../data/repositories/medication_repository.dart';
import '../data/repositories/member_repository.dart';
import '../data/session/session_store.dart';
import '../domain/security/password_hasher.dart';
import '../domain/services/auth_service.dart';
import '../domain/services/data_export_service.dart';
import '../domain/services/demo_data_service.dart';
import '../domain/services/dose_service.dart';
import '../domain/services/medication_service.dart';
import '../domain/services/member_service.dart';
import '../domain/services/report_service.dart';
import '../domain/services/settings_service.dart';
import '../domain/services/stock_service.dart';
import '../notifications/notification_gateway.dart';
import '../notifications/notification_payload.dart';
import '../notifications/reminder_service.dart';
import 'auth_controller.dart';

// ---------------------------------------------------------------------------
// Infraestrutura (sobrescrita em main.dart e nos testes)
// ---------------------------------------------------------------------------

final databaseProvider =
    Provider<AppDatabase>((ref) => throw UnimplementedError('databaseProvider não configurado'));

final sessionStoreProvider = Provider<SessionStore>((ref) => SecureSessionStore());

final notificationGatewayProvider =
    Provider<NotificationGateway>((ref) => NoopNotificationGateway());

final passwordHasherProvider = Provider<PasswordHasher>((ref) => const PasswordHasher());

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---------------------------------------------------------------------------
// Repositórios e serviços
// ---------------------------------------------------------------------------

final groupRepositoryProvider = Provider((ref) => GroupRepository(ref.watch(databaseProvider)));
final memberRepositoryProvider = Provider((ref) => MemberRepository(ref.watch(databaseProvider)));
final medicationRepositoryProvider =
    Provider((ref) => MedicationRepository(ref.watch(databaseProvider)));
final doseLogRepositoryProvider = Provider((ref) => DoseLogRepository(ref.watch(databaseProvider)));

final authServiceProvider = Provider((ref) => AuthService(
      ref.watch(groupRepositoryProvider),
      ref.watch(sessionStoreProvider),
      ref.watch(passwordHasherProvider),
      clock: ref.watch(clockProvider),
    ));

final memberServiceProvider = Provider((ref) => MemberService(ref.watch(memberRepositoryProvider)));

final medicationServiceProvider = Provider((ref) => MedicationService(
    ref.watch(medicationRepositoryProvider), ref.watch(memberRepositoryProvider)));

final doseServiceProvider = Provider((ref) => DoseService(
      ref.watch(databaseProvider),
      ref.watch(medicationRepositoryProvider),
      ref.watch(memberRepositoryProvider),
      ref.watch(doseLogRepositoryProvider),
    ));

final stockServiceProvider = Provider(
    (ref) => StockService(ref.watch(databaseProvider), ref.watch(medicationRepositoryProvider)));

final reportServiceProvider = Provider((ref) => ReportService(
      ref.watch(doseServiceProvider),
      ref.watch(medicationServiceProvider),
      ref.watch(memberRepositoryProvider),
    ));

final settingsServiceProvider =
    Provider((ref) => SettingsService(ref.watch(groupRepositoryProvider)));

final demoDataServiceProvider = Provider((ref) => DemoDataService(
      ref.watch(databaseProvider),
      ref.watch(memberRepositoryProvider),
      ref.watch(medicationRepositoryProvider),
      ref.watch(doseLogRepositoryProvider),
    ));

final dataExportServiceProvider =
    Provider((ref) => DataExportService(ref.watch(databaseProvider)));

final reminderServiceProvider = Provider((ref) => ReminderService(
      gateway: ref.watch(notificationGatewayProvider),
      doses: ref.watch(doseServiceProvider),
      medications: ref.watch(medicationServiceProvider),
      settings: ref.watch(settingsServiceProvider),
      clock: ref.watch(clockProvider),
    ));

// ---------------------------------------------------------------------------
// Estado da sessão e preferências
// ---------------------------------------------------------------------------

/// Incrementa sempre que algum dado muda no banco: as consultas abaixo
/// observam este valor e são refeitas automaticamente.
class DbRevision extends Notifier<int> {
  @override
  int build() {
    final db = ref.watch(databaseProvider);
    final sub = db.changes.listen((v) => state = v);
    ref.onDispose(sub.cancel);
    return db.revision;
  }
}

final dbRevisionProvider = NotifierProvider<DbRevision, int>(DbRevision.new);

/// ID do grupo autenticado. Lança erro se não houver sessão.
final groupIdProvider = Provider<int>((ref) {
  final id = ref.watch(authControllerProvider.select((s) => s.group?.id));
  if (id == null) throw StateError('Nenhum grupo autenticado.');
  return id;
});

final settingsProvider = FutureProvider<AppSettings>((ref) async {
  ref.watch(dbRevisionProvider);
  final id = ref.watch(authControllerProvider.select((s) => s.group?.id));
  if (id == null) return const AppSettings();
  return ref.watch(settingsServiceProvider).load(id);
});

/// Preferências já carregadas (ou padrão enquanto carrega).
final currentSettingsProvider = Provider<AppSettings>(
    (ref) => ref.watch(settingsProvider).value ?? const AppSettings());

// ---------------------------------------------------------------------------
// Consultas de dados para as telas
// ---------------------------------------------------------------------------

final membersProvider = FutureProvider.autoDispose<List<Member>>((ref) {
  ref.watch(dbRevisionProvider);
  return ref.watch(memberServiceProvider).list(ref.watch(groupIdProvider));
});

final memberProvider = FutureProvider.autoDispose.family<Member, int>((ref, id) {
  ref.watch(dbRevisionProvider);
  return ref.watch(memberServiceProvider).get(ref.watch(groupIdProvider), id);
});

typedef MedicationFilter = ({String query, int? memberId});

final medicationsProvider = FutureProvider.autoDispose
    .family<List<MedicationOverview>, MedicationFilter>((ref, f) {
  ref.watch(dbRevisionProvider);
  return ref.watch(medicationServiceProvider).overview(ref.watch(groupIdProvider),
      query: f.query, memberId: f.memberId, now: ref.watch(clockProvider)());
});

final medicationDetailProvider =
    FutureProvider.autoDispose.family<MedicationDetail, int>((ref, id) {
  ref.watch(dbRevisionProvider);
  return ref
      .watch(medicationServiceProvider)
      .detail(ref.watch(groupIdProvider), id, now: ref.watch(clockProvider)());
});

/// Cronograma de um dia (opcionalmente de um membro).
final dayScheduleProvider = FutureProvider.autoDispose
    .family<List<DoseOccurrence>, ({DateTime day, int? memberId})>((ref, a) async {
  ref.watch(dbRevisionProvider);
  final settings = await ref.watch(settingsProvider.future);
  return ref.watch(doseServiceProvider).occurrences(
        ref.watch(groupIdProvider),
        startOfDay(a.day),
        endOfDay(a.day),
        memberId: a.memberId,
        now: ref.watch(clockProvider)(),
        tolerance: settings.missedTolerance,
      );
});

/// Próximas doses de um medicamento (tela de detalhes).
final medicationUpcomingProvider =
    FutureProvider.autoDispose.family<List<DoseOccurrence>, int>((ref, medId) async {
  ref.watch(dbRevisionProvider);
  final settings = await ref.watch(settingsProvider.future);
  final now = ref.watch(clockProvider)();
  return ref.watch(doseServiceProvider).occurrences(
      ref.watch(groupIdProvider), startOfDay(now), addDays(endOfDay(now), 1),
      medicationId: medId, now: now, tolerance: settings.missedTolerance);
});

final doseOccurrenceProvider =
    FutureProvider.autoDispose.family<DoseOccurrence, DoseRef>((ref, r) async {
  ref.watch(dbRevisionProvider);
  final settings = await ref.watch(settingsProvider.future);
  final groupId = ref.watch(groupIdProvider);
  if (r.groupId != groupId) throw StateError('Dose de outro grupo.');
  return ref.watch(doseServiceProvider).occurrence(groupId, r.medicationId, r.scheduledAt,
      now: ref.watch(clockProvider)(), tolerance: settings.missedTolerance);
});

typedef HistoryFilter = ({
  DateTime from,
  DateTime to,
  int? memberId,
  int? medicationId,
  DoseStatus? status,
});

/// Histórico de administrações (somente doses já registradas/vencidas).
final historyProvider =
    FutureProvider.autoDispose.family<List<DoseOccurrence>, HistoryFilter>((ref, f) async {
  ref.watch(dbRevisionProvider);
  final settings = await ref.watch(settingsProvider.future);
  final now = ref.watch(clockProvider)();
  final to = endOfDay(f.to).isAfter(now) ? now : endOfDay(f.to);
  final list = await ref.watch(doseServiceProvider).occurrences(
        ref.watch(groupIdProvider),
        startOfDay(f.from),
        to,
        memberId: f.memberId,
        medicationId: f.medicationId,
        now: now,
        tolerance: settings.missedTolerance,
      );
  final filtered = list.where((o) {
    if (o.state == OccurrenceState.upcoming) return false;
    if (f.status == null) return true;
    return switch (f.status!) {
      DoseStatus.taken => o.state == OccurrenceState.taken,
      DoseStatus.missed => o.state == OccurrenceState.missed,
      DoseStatus.postponed => o.state == OccurrenceState.postponed,
    };
  }).toList();
  return filtered.reversed.toList();
});

final dashboardProvider = FutureProvider.autoDispose<DashboardData>((ref) async {
  ref.watch(dbRevisionProvider);
  final settings = await ref.watch(settingsProvider.future);
  return ref.watch(reportServiceProvider).dashboard(
        ref.watch(groupIdProvider),
        now: ref.watch(clockProvider)(),
        tolerance: settings.missedTolerance,
        endingSoonDays: settings.endingSoonDays,
      );
});

typedef ReportFilter = ({int days, int? memberId});

final reportProvider =
    FutureProvider.autoDispose.family<ReportData, ReportFilter>((ref, f) async {
  ref.watch(dbRevisionProvider);
  final settings = await ref.watch(settingsProvider.future);
  final now = ref.watch(clockProvider)();
  return ref.watch(reportServiceProvider).report(
        ref.watch(groupIdProvider),
        from: addDays(startOfDay(now), -(f.days - 1)),
        to: now,
        now: now,
        tolerance: settings.missedTolerance,
        memberId: f.memberId,
      );
});

final stockMovementsProvider =
    FutureProvider.autoDispose.family<List<StockMovement>, int>((ref, medId) {
  ref.watch(dbRevisionProvider);
  return ref.watch(stockServiceProvider).movements(ref.watch(groupIdProvider), medId);
});

final hasDemoDataProvider = FutureProvider.autoDispose<bool>((ref) {
  ref.watch(dbRevisionProvider);
  return ref.watch(demoDataServiceProvider).hasDemoData(ref.watch(groupIdProvider));
});
