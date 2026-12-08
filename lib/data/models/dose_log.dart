import '../../core/utils/date_utils.dart';

/// Situação registrada de uma dose.
enum DoseStatus {
  taken('Tomada'),
  postponed('Adiada'),
  missed('Esquecida');

  const DoseStatus(this.label);
  final String label;

  static DoseStatus fromName(String n) => DoseStatus.values.firstWhere((s) => s.name == n);
}

/// Registro de administração de uma dose programada.
///
/// Existe no máximo um registro por (medicamento, horário programado); mudanças
/// de situação atualizam o mesmo registro.
class DoseLog {
  const DoseLog({
    this.id,
    required this.groupId,
    required this.medicationId,
    required this.memberId,
    required this.scheduledAt,
    required this.status,
    this.confirmedAt,
    this.postponedUntil,
    this.automatic = false,
    this.stockDeducted = 0,
    required this.updatedAt,
  });

  final int? id;
  final int groupId;
  final int medicationId;
  final int memberId;
  final DateTime scheduledAt;
  final DoseStatus status;

  /// Momento em que a dose foi efetivamente tomada.
  final DateTime? confirmedAt;

  /// Novo horário do lembrete quando a dose foi adiada.
  final DateTime? postponedUntil;

  /// `true` quando o sistema marcou a dose como esquecida automaticamente.
  final bool automatic;

  /// Quanto foi descontado do estoque por este registro (para estorno correto).
  final double stockDeducted;
  final DateTime updatedAt;

  factory DoseLog.fromMap(Map<String, Object?> m) => DoseLog(
        id: m['id'] as int,
        groupId: m['group_id'] as int,
        medicationId: m['medication_id'] as int,
        memberId: m['member_id'] as int,
        scheduledAt: fromDbDateTime(m['scheduled_at'] as String),
        status: DoseStatus.fromName(m['status'] as String),
        confirmedAt: fromDbDateTimeOrNull(m['confirmed_at']),
        postponedUntil: fromDbDateTimeOrNull(m['postponed_until']),
        automatic: (m['automatic'] as int? ?? 0) == 1,
        stockDeducted: (m['stock_deducted'] as num? ?? 0).toDouble(),
        updatedAt: fromDbDateTime(m['updated_at'] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'group_id': groupId,
        'medication_id': medicationId,
        'member_id': memberId,
        'scheduled_at': toDbDateTime(scheduledAt),
        'status': status.name,
        'confirmed_at': confirmedAt == null ? null : toDbDateTime(confirmedAt!),
        'postponed_until': postponedUntil == null ? null : toDbDateTime(postponedUntil!),
        'automatic': automatic ? 1 : 0,
        'stock_deducted': stockDeducted,
        'updated_at': toDbDateTime(updatedAt),
      };
}
