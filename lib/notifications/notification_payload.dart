import 'dart:convert';

import '../core/utils/date_utils.dart';

/// IDs das ações exibidas na notificação de dose.
class NotificationActions {
  NotificationActions._();
  static const take = 'take';
  static const snooze = 'snooze';
  static const skip = 'skip';
  static const all = {take, snooze, skip};
}

/// Referência a uma dose (medicamento + horário programado).
class DoseRef {
  const DoseRef(this.groupId, this.medicationId, this.scheduledAt);
  final int groupId;
  final int medicationId;
  final DateTime scheduledAt;

  String toPayload() => jsonEncode({
        't': 'dose',
        'g': groupId,
        'm': medicationId,
        's': toDbDateTime(scheduledAt),
      });

  static DoseRef? fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final m = jsonDecode(payload) as Map<String, dynamic>;
      if (m['t'] != 'dose') return null;
      return DoseRef(m['g'] as int, m['m'] as int, fromDbDateTime(m['s'] as String));
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DoseRef &&
      other.groupId == groupId &&
      other.medicationId == medicationId &&
      other.scheduledAt == scheduledAt;

  @override
  int get hashCode => Object.hash(groupId, medicationId, scheduledAt);
}

/// Payload de notificações informativas (estoque, fim de tratamento).
String medicationPayload(int groupId, int medicationId) =>
    jsonEncode({'t': 'med', 'g': groupId, 'm': medicationId});

int? medicationIdFromPayload(String? payload) {
  if (payload == null) return null;
  try {
    final m = jsonDecode(payload) as Map<String, dynamic>;
    return m['t'] == 'med' ? m['m'] as int : null;
  } catch (_) {
    return null;
  }
}

/// ID estável (31 bits, FNV-1a) para uma chave textual.
int stableNotificationId(String key) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(key)) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

int doseNotificationId(int medicationId, DateTime scheduledAt) =>
    stableNotificationId('dose|$medicationId|${toDbDateTime(scheduledAt)}');

int lowStockNotificationId(int medicationId) => stableNotificationId('low|$medicationId');

int endingNotificationId(int medicationId) => stableNotificationId('end|$medicationId');
