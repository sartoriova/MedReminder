import 'package:med_reminder/data/db/app_database.dart';
import 'package:med_reminder/data/models/dose_schedule.dart';
import 'package:med_reminder/data/models/medication.dart';
import 'package:med_reminder/data/models/member.dart';
import 'package:med_reminder/data/repositories/dose_log_repository.dart';
import 'package:med_reminder/data/repositories/group_repository.dart';
import 'package:med_reminder/data/repositories/medication_repository.dart';
import 'package:med_reminder/data/repositories/member_repository.dart';
import 'package:med_reminder/data/session/session_store.dart';
import 'package:med_reminder/domain/security/password_hasher.dart';
import 'package:med_reminder/domain/services/auth_service.dart';
import 'package:med_reminder/domain/services/dose_service.dart';
import 'package:med_reminder/domain/services/medication_service.dart';
import 'package:med_reminder/domain/services/member_service.dart';
import 'package:med_reminder/domain/services/report_service.dart';
import 'package:med_reminder/domain/services/settings_service.dart';
import 'package:med_reminder/domain/services/stock_service.dart';
import 'package:med_reminder/notifications/notification_gateway.dart';
import 'package:med_reminder/notifications/reminder_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Ambiente de teste com banco SQLite real (em memória) e todos os serviços.
class TestEnv {
  TestEnv._(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now {
    groups = GroupRepository(db);
    members = MemberRepository(db);
    meds = MedicationRepository(db);
    logs = DoseLogRepository(db);
    session = InMemorySessionStore();
    auth = AuthService(groups, session, const PasswordHasher(iterations: 1000, runInIsolate: false),
        clock: this.clock);
    memberService = MemberService(members);
    medicationService = MedicationService(meds, members);
    doseService = DoseService(db, meds, members, logs);
    stockService = StockService(db, meds);
    reportService = ReportService(doseService, medicationService, members);
    settingsService = SettingsService(groups);
    gateway = NoopNotificationGateway();
    reminders = ReminderService(
      gateway: gateway,
      doses: doseService,
      medications: medicationService,
      settings: settingsService,
      clock: this.clock,
    );
  }

  final AppDatabase db;
  DateTime Function() clock;
  late final GroupRepository groups;
  late final MemberRepository members;
  late final MedicationRepository meds;
  late final DoseLogRepository logs;
  late final InMemorySessionStore session;
  late final AuthService auth;
  late final MemberService memberService;
  late final MedicationService medicationService;
  late final DoseService doseService;
  late final StockService stockService;
  late final ReportService reportService;
  late final SettingsService settingsService;
  late final NoopNotificationGateway gateway;
  late final ReminderService reminders;

  static bool _ffi = false;

  static Future<TestEnv> create({String? path, DateTime Function()? clock}) async {
    if (!_ffi) {
      sqfliteFfiInit();
      _ffi = true;
    }
    final db = await AppDatabase.open(factory: databaseFactoryFfi, path: path ?? inMemoryDatabasePath);
    return TestEnv._(db, clock: clock);
  }

  Future<void> dispose() => db.close();

  /// Cria um grupo e retorna o id.
  Future<int> group([String login = 'familiasilva']) async {
    final g = await auth.register(
        name: 'Família $login', login: login, password: 'senha123', confirmPassword: 'senha123');
    return g.id;
  }

  Future<Member> member(int groupId, [String name = 'Maria']) =>
      memberService.create(groupId, Member(groupId: groupId, name: name));

  Medication medDraft(int groupId, int memberId,
          {String name = 'Paracetamol',
          double stock = 20,
          double minimum = 5,
          double doseAmount = 1}) =>
      Medication(
        groupId: groupId,
        memberId: memberId,
        name: name,
        dosage: '500 mg',
        form: AdministrationForm.comprimido,
        stockQuantity: stock,
        stockMinimum: minimum,
        doseAmount: doseAmount,
      );

  /// Paracetamol 08:00, 14:00, 20:00 por [days] dias a partir de [start].
  DoseSchedule threeTimes(DateTime start, {int? days = 5, DateTime? trackingFrom}) => DoseSchedule(
        type: FrequencyType.fixedTimes,
        timesMinutes: const [8 * 60, 14 * 60, 20 * 60],
        startDate: start,
        durationDays: days,
        trackingFrom: trackingFrom ?? start,
      );
}
