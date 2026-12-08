import '../../data/repositories/group_repository.dart';

/// Preferências do grupo (salvas no banco, por grupo).
class AppSettings {
  const AppSettings({
    this.remindersEnabled = true,
    this.snoozeMinutes = 15,
    this.missedAfterMinutes = 180,
    this.lowStockAlerts = true,
    this.endingAlerts = true,
    this.endingSoonDays = 3,
    this.textScale = 1.0,
  });

  /// Lembretes de dose ativados.
  final bool remindersEnabled;

  /// Quanto tempo uma dose é adiada ao tocar em "Adiar".
  final int snoozeMinutes;

  /// Após quanto tempo sem registro a dose passa a ser considerada esquecida.
  final int missedAfterMinutes;
  final bool lowStockAlerts;
  final bool endingAlerts;

  /// Quantos dias antes do fim o tratamento é considerado "perto do fim".
  final int endingSoonDays;

  /// Escala de texto do app (acessibilidade).
  final double textScale;

  Duration get missedTolerance => Duration(minutes: missedAfterMinutes);

  factory AppSettings.fromMap(Map<String, String> m) {
    const d = AppSettings();
    return AppSettings(
      remindersEnabled: (m['reminders_enabled'] ?? '1') == '1',
      snoozeMinutes: int.tryParse(m['snooze_minutes'] ?? '') ?? d.snoozeMinutes,
      missedAfterMinutes: int.tryParse(m['missed_after_minutes'] ?? '') ?? d.missedAfterMinutes,
      lowStockAlerts: (m['low_stock_alerts'] ?? '1') == '1',
      endingAlerts: (m['ending_alerts'] ?? '1') == '1',
      endingSoonDays: int.tryParse(m['ending_soon_days'] ?? '') ?? d.endingSoonDays,
      textScale: double.tryParse(m['text_scale'] ?? '') ?? d.textScale,
    );
  }

  Map<String, String> toMap() => {
        'reminders_enabled': remindersEnabled ? '1' : '0',
        'snooze_minutes': '$snoozeMinutes',
        'missed_after_minutes': '$missedAfterMinutes',
        'low_stock_alerts': lowStockAlerts ? '1' : '0',
        'ending_alerts': endingAlerts ? '1' : '0',
        'ending_soon_days': '$endingSoonDays',
        'text_scale': '$textScale',
      };

  AppSettings copyWith({
    bool? remindersEnabled,
    int? snoozeMinutes,
    int? missedAfterMinutes,
    bool? lowStockAlerts,
    bool? endingAlerts,
    int? endingSoonDays,
    double? textScale,
  }) =>
      AppSettings(
        remindersEnabled: remindersEnabled ?? this.remindersEnabled,
        snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
        missedAfterMinutes: missedAfterMinutes ?? this.missedAfterMinutes,
        lowStockAlerts: lowStockAlerts ?? this.lowStockAlerts,
        endingAlerts: endingAlerts ?? this.endingAlerts,
        endingSoonDays: endingSoonDays ?? this.endingSoonDays,
        textScale: textScale ?? this.textScale,
      );
}

class SettingsService {
  SettingsService(this._groups);
  final GroupRepository _groups;

  Future<AppSettings> load(int groupId) async =>
      AppSettings.fromMap(await _groups.settings(groupId));

  Future<void> save(int groupId, AppSettings s) async {
    for (final e in s.toMap().entries) {
      await _groups.putSetting(groupId, e.key, e.value);
    }
  }
}
