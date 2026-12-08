import 'package:flutter/material.dart';

import '../../data/models/dose_occurrence.dart';
import '../../data/models/medication.dart';

/// Paleta do MedReminder: verde-azulado (saúde/confiança) com acentos suaves.
/// Todas as combinações texto/fundo usadas atendem contraste WCAG AA (≥ 4,5:1).
class AppColors {
  AppColors._();

  static const primary = Color(0xFF0B7A75);
  static const primaryDark = Color(0xFF075955);
  static const primarySoft = Color(0xFFD7F0EC);
  static const secondary = Color(0xFF2F5DA8);
  static const secondarySoft = Color(0xFFE3ECFA);

  static const background = Color(0xFFF3F7F6);
  static const surface = Colors.white;
  static const border = Color(0xFFDCE6E4);
  static const text = Color(0xFF10302D);
  static const textMuted = Color(0xFF4E6461);

  static const success = Color(0xFF17804F);
  static const successSoft = Color(0xFFDDF3E7);
  static const warning = Color(0xFF9A5B00);
  static const warningSoft = Color(0xFFFFEFD2);
  static const danger = Color(0xFFBF2B37);
  static const dangerSoft = Color(0xFFFCE3E5);
  static const overdue = Color(0xFFB8520A);
  static const overdueSoft = Color(0xFFFFE6D5);

  /// Gráficos: par azul/laranja validado para daltonismo (protan/deutan/tritan),
  /// sempre acompanhado de legenda e rótulos.
  static const chartTaken = Color(0xFF1565C0);
  static const chartMissed = Color(0xFFD84315);
  static const chartGrid = Color(0xFFE3EAE9);

  /// Cores dos membros (texto branco legível sobre todas).
  static const memberPalette = [
    Color(0xFF0B7A75),
    Color(0xFF3F51B5),
    Color(0xFFC2185B),
    Color(0xFF8E5A00),
    Color(0xFF6A3FB5),
    Color(0xFF2E7D32),
    Color(0xFFB23A1E),
    Color(0xFF1565C0),
  ];

  static Color member(int index) => memberPalette[index % memberPalette.length];

  static Color stateColor(OccurrenceState s) => switch (s) {
        OccurrenceState.taken => success,
        OccurrenceState.missed => danger,
        OccurrenceState.postponed => warning,
        OccurrenceState.overdue => overdue,
        OccurrenceState.upcoming => secondary,
      };

  static Color stateSoft(OccurrenceState s) => switch (s) {
        OccurrenceState.taken => successSoft,
        OccurrenceState.missed => dangerSoft,
        OccurrenceState.postponed => warningSoft,
        OccurrenceState.overdue => overdueSoft,
        OccurrenceState.upcoming => secondarySoft,
      };

  static IconData stateIcon(OccurrenceState s) => switch (s) {
        OccurrenceState.taken => Icons.check_circle_rounded,
        OccurrenceState.missed => Icons.cancel_rounded,
        OccurrenceState.postponed => Icons.snooze_rounded,
        OccurrenceState.overdue => Icons.error_rounded,
        OccurrenceState.upcoming => Icons.schedule_rounded,
      };

  static IconData formIcon(AdministrationForm f) => switch (f) {
        AdministrationForm.comprimido => Icons.medication_rounded,
        AdministrationForm.capsula => Icons.medication_outlined,
        AdministrationForm.gotas => Icons.water_drop_rounded,
        AdministrationForm.xarope => Icons.medication_liquid_rounded,
        AdministrationForm.pomada => Icons.healing_rounded,
        AdministrationForm.injecao => Icons.vaccines_rounded,
        AdministrationForm.inalacao => Icons.air_rounded,
        AdministrationForm.outro => Icons.medical_services_rounded,
      };
}
