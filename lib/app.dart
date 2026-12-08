import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'notifications/notification_payload.dart';
import 'router.dart';
import 'state/auth_controller.dart';
import 'state/providers.dart';

/// Toque em notificação aguardando o login/restauração da sessão.
class PendingNotificationTap extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? payload) => state = payload;
}

final pendingNotificationTapProvider =
    NotifierProvider<PendingNotificationTap, String?>(PendingNotificationTap.new);

class MedReminderApp extends ConsumerWidget {
  const MedReminderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final textScale = ref.watch(currentSettingsProvider).textScale;

    // Abre a tela certa ao tocar em uma notificação (assim que houver sessão).
    void openPending() {
      final payload = ref.read(pendingNotificationTapProvider);
      final auth = ref.read(authControllerProvider);
      if (payload == null || !auth.isAuthenticated) return;
      ref.read(pendingNotificationTapProvider.notifier).set(null);
      final dose = DoseRef.fromPayload(payload);
      if (dose != null && dose.groupId == auth.group!.id) {
        router.push('/dose?m=${dose.medicationId}'
            '&s=${Uri.encodeComponent(dose.scheduledAt.toIso8601String())}');
        return;
      }
      final medId = medicationIdFromPayload(payload);
      if (medId != null) router.push('/medications/$medId');
    }

    ref.listen(pendingNotificationTapProvider, (_, _) => openPending());
    ref.listen(authControllerProvider, (prev, next) {
      if (next.isAuthenticated && !(prev?.isAuthenticated ?? false)) {
        Future.delayed(const Duration(milliseconds: 400), openPending);
      }
    });

    return MaterialApp.router(
      title: 'MedReminder',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        // Respeita a fonte do sistema e aplica a escala escolhida no app.
        final mq = MediaQuery.of(context);
        final system = mq.textScaler.scale(1);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear((system * textScale).clamp(1.0, 2.2))),
          child: child!,
        );
      },
    );
  }
}
