import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notification_payload.dart';
import 'notification_planner.dart';

/// Abstração do sistema de notificações (permite testar sem o plugin).
abstract class NotificationGateway {
  /// Limite de lembretes agendados ao mesmo tempo nesta plataforma.
  int get maxScheduled;

  /// Substitui todos os lembretes agendados pelos informados.
  Future<void> replaceScheduled(List<PlannedNotification> list);

  /// Exibe uma notificação imediatamente (ex.: estoque baixo).
  Future<void> show(int id, String title, String body, {String? payload});

  /// Remove uma notificação (exibida ou agendada).
  Future<void> cancel(int id);

  /// Remove todas as notificações (ex.: ao sair da conta).
  Future<void> cancelAll();

  Future<bool> requestPermissions();

  Future<bool> notificationsEnabled();

  /// `true` se o Android permite alarmes exatos (lembretes no minuto certo).
  Future<bool> canScheduleExact();
}

/// Inicializa o banco de fusos horários e define o fuso local do aparelho.
Future<void> initTimeZones() async {
  tzdata.initializeTimeZones();
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(info.identifier));
  } catch (_) {
    // Fallback: fuso fixo equivalente ao deslocamento atual do aparelho.
    final offset = DateTime.now().timeZoneOffset.inHours;
    final name = offset == 0
        ? 'Etc/UTC'
        : 'Etc/GMT${offset > 0 ? '-' : '+'}${offset.abs()}'; // sinal invertido no padrão Etc
    try {
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
  }
}

/// Implementação real com flutter_local_notifications.
class LocalNotificationGateway implements NotificationGateway {
  LocalNotificationGateway([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const doseChannelId = 'dose_reminders';
  static const alertChannelId = 'stock_alerts';
  static const doseCategory = 'dose_actions';
  static const _brand = Color(0xFF0B7A75);

  static InitializationSettings get initializationSettings => InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              doseCategory,
              actions: [
                DarwinNotificationAction.plain(NotificationActions.take, '✓ Tomei'),
                DarwinNotificationAction.plain(NotificationActions.snooze, 'Adiar'),
                DarwinNotificationAction.plain(NotificationActions.skip, 'Esqueci',
                    options: {DarwinNotificationActionOption.destructive}),
              ],
            ),
          ],
        ),
      );

  /// Inicializa o plugin, registrando os tratadores de toque/ação.
  Future<void> initialize({
    required DidReceiveNotificationResponseCallback onResponse,
    required DidReceiveBackgroundNotificationResponseCallback onBackgroundResponse,
  }) async {
    await _plugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: onResponse,
      onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
    );
  }

  Future<NotificationAppLaunchDetails?> launchDetails() =>
      _plugin.getNotificationAppLaunchDetails();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  int get maxScheduled => !kIsWeb && Platform.isIOS ? 60 : 300;

  NotificationDetails _doseDetails(String snoozeLabel) => NotificationDetails(
        android: AndroidNotificationDetails(
          doseChannelId,
          'Lembretes de doses',
          channelDescription: 'Avisa no horário de cada dose programada.',
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          color: _brand,
          styleInformation: const BigTextStyleInformation(''),
          actions: [
            const AndroidNotificationAction(NotificationActions.take, '✓ Tomei'),
            AndroidNotificationAction(NotificationActions.snooze, snoozeLabel),
            const AndroidNotificationAction(NotificationActions.skip, 'Esqueci'),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          categoryIdentifier: doseCategory,
          interruptionLevel: InterruptionLevel.timeSensitive,
          presentAlert: true,
          presentSound: true,
          presentBanner: true,
          presentList: true,
        ),
      );

  static const NotificationDetails _alertDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      alertChannelId,
      'Alertas de estoque e tratamento',
      channelDescription: 'Estoque baixo e tratamentos perto do fim.',
      importance: Importance.high,
      priority: Priority.high,
      color: _brand,
      styleInformation: BigTextStyleInformation(''),
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
  );

  /// Rótulo do botão "Adiar" (ex.: "Adiar 15 min").
  String snoozeLabel = 'Adiar 15 min';

  @override
  Future<void> replaceScheduled(List<PlannedNotification> list) async {
    await _plugin.cancelAllPendingNotifications();
    if (list.isEmpty) return;
    final mode = await canScheduleExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final doseDetails = _doseDetails(snoozeLabel);
    for (final n in list) {
      await _plugin.zonedSchedule(
        id: n.id,
        scheduledDate: tz.TZDateTime.from(n.when, tz.local),
        notificationDetails: n.kind == PlannedKind.dose ? doseDetails : _alertDetails,
        androidScheduleMode: mode,
        title: n.title,
        body: n.body,
        payload: n.payload,
      );
    }
  }

  @override
  Future<void> show(int id, String title, String body, {String? payload}) =>
      _plugin.show(
          id: id, title: title, body: body, notificationDetails: _alertDetails, payload: payload);

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      final granted = await _android?.requestNotificationsPermission() ?? false;
      if (!(await _android?.canScheduleExactNotifications() ?? true)) {
        await _android?.requestExactAlarmsPermission();
      }
      return granted;
    }
    if (Platform.isIOS) {
      return await _ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    return false;
  }

  @override
  Future<bool> notificationsEnabled() async {
    if (!kIsWeb && Platform.isAndroid) return await _android?.areNotificationsEnabled() ?? false;
    if (!kIsWeb && Platform.isIOS) {
      final p = await _ios?.checkPermissions();
      return p?.isEnabled ?? false;
    }
    return false;
  }

  @override
  Future<bool> canScheduleExact() async {
    if (!kIsWeb && Platform.isAndroid) {
      return await _android?.canScheduleExactNotifications() ?? false;
    }
    return true;
  }
}

/// Implementação vazia (testes e plataformas sem suporte).
class NoopNotificationGateway implements NotificationGateway {
  final List<PlannedNotification> scheduled = [];
  final List<(int, String, String)> shown = [];
  final Set<int> cancelled = {};

  @override
  int get maxScheduled => 300;
  @override
  Future<void> replaceScheduled(List<PlannedNotification> list) async {
    scheduled
      ..clear()
      ..addAll(list);
  }

  @override
  Future<void> show(int id, String title, String body, {String? payload}) async =>
      shown.add((id, title, body));
  @override
  Future<void> cancel(int id) async => cancelled.add(id);
  @override
  Future<void> cancelAll() async => scheduled.clear();
  @override
  Future<bool> requestPermissions() async => true;
  @override
  Future<bool> notificationsEnabled() async => true;
  @override
  Future<bool> canScheduleExact() async => true;
}
