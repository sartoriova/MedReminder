import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/db/app_database.dart';
import '../data/repositories/dose_log_repository.dart';
import '../data/repositories/group_repository.dart';
import '../data/repositories/medication_repository.dart';
import '../data/repositories/member_repository.dart';
import '../data/session/session_store.dart';
import '../domain/security/password_hasher.dart';
import '../domain/services/auth_service.dart';
import '../domain/services/dose_service.dart';
import '../domain/services/medication_service.dart';
import '../domain/services/settings_service.dart';
import 'notification_gateway.dart';
import 'notification_payload.dart';
import 'reminder_service.dart';

/// Tratador das ações de notificação quando o app está fechado ou em segundo
/// plano. Roda em um isolate separado, por isso abre seu próprio acesso ao banco.
@pragma('vm:entry-point')
Future<void> notificationBackgroundHandler(NotificationResponse response) async {
  final actionId = response.actionId;
  final ref = DoseRef.fromPayload(response.payload);
  if (actionId == null || ref == null || !NotificationActions.all.contains(actionId)) return;

  DartPluginRegistrant.ensureInitialized();
  AppDatabase? db;
  try {
    await initTimeZones();
    db = await AppDatabase.open();
    final groups = GroupRepository(db);
    // Só registra se o aparelho ainda estiver conectado ao mesmo grupo.
    final auth = AuthService(groups, SecureSessionStore(), const PasswordHasher());
    final group = await auth.restoreSession();
    if (group == null || group.id != ref.groupId) return;

    final meds = MedicationRepository(db);
    final members = MemberRepository(db);
    final doseService = DoseService(db, meds, members, DoseLogRepository(db));
    final reminders = ReminderService(
      gateway: LocalNotificationGateway(),
      doses: doseService,
      medications: MedicationService(meds, members),
      settings: SettingsService(groups),
    );
    await reminders.handleAction(actionId, ref, activeGroupId: group.id);
  } catch (_) {
    // Falhas aqui não podem derrubar o app; a dose continua pendente e o
    // usuário poderá registrá-la ao abrir o MedReminder.
  } finally {
    await db?.close();
  }
}
