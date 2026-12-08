import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'data/db/app_database.dart';
import 'notifications/background_handler.dart';
import 'notifications/notification_gateway.dart';
import 'notifications/notification_payload.dart';
import 'state/auth_controller.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  await initTimeZones();

  final db = await AppDatabase.open();
  final gateway = LocalNotificationGateway();
  final container = ProviderContainer(overrides: [
    databaseProvider.overrideWithValue(db),
    notificationGatewayProvider.overrideWithValue(gateway),
  ]);

  Future<void> onResponse(NotificationResponse r) async {
    final action = r.actionId;
    final dose = DoseRef.fromPayload(r.payload);
    if (action != null && NotificationActions.all.contains(action) && dose != null) {
      // Ação tocada com o app aberto: registra direto.
      final auth = container.read(authControllerProvider);
      if (!auth.isAuthenticated) return;
      try {
        await container
            .read(reminderServiceProvider)
            .handleAction(action, dose, activeGroupId: auth.group!.id);
      } catch (_) {
        // Se falhar, abre a tela da dose para o usuário registrar manualmente.
        container.read(pendingNotificationTapProvider.notifier).set(r.payload);
      }
      return;
    }
    container.read(pendingNotificationTapProvider.notifier).set(r.payload);
  }

  try {
    await gateway.initialize(
      onResponse: onResponse,
      onBackgroundResponse: notificationBackgroundHandler,
    );
    // App aberto a partir de um toque na notificação.
    final launch = await gateway.launchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      final r = launch!.notificationResponse;
      if (r != null) await onResponse(r);
    }
  } catch (_) {
    // Plataforma sem suporte a notificações: o app funciona normalmente.
  }

  runApp(UncontrolledProviderScope(container: container, child: const MedReminderApp()));
}
