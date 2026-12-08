import '../../core/utils/date_utils.dart';

enum StockReason {
  initial('Estoque inicial'),
  dose('Dose tomada'),
  doseReverted('Registro de dose desfeito'),
  restock('Reposição'),
  adjustment('Ajuste manual');

  const StockReason(this.label);
  final String label;

  static StockReason fromName(String n) =>
      StockReason.values.firstWhere((r) => r.name == n, orElse: () => StockReason.adjustment);
}

/// Movimentação de estoque (auditoria de entradas e saídas).
class StockMovement {
  const StockMovement({
    this.id,
    required this.medicationId,
    required this.delta,
    required this.quantityAfter,
    required this.reason,
    this.note,
    required this.createdAt,
  });

  final int? id;
  final int medicationId;
  final double delta;
  final double quantityAfter;
  final StockReason reason;
  final String? note;
  final DateTime createdAt;

  factory StockMovement.fromMap(Map<String, Object?> m) => StockMovement(
        id: m['id'] as int,
        medicationId: m['medication_id'] as int,
        delta: (m['delta'] as num).toDouble(),
        quantityAfter: (m['quantity_after'] as num).toDouble(),
        reason: StockReason.fromName(m['reason'] as String),
        note: m['note'] as String?,
        createdAt: fromDbDateTime(m['created_at'] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'medication_id': medicationId,
        'delta': delta,
        'quantity_after': quantityAfter,
        'reason': reason.name,
        'note': note,
        'created_at': toDbDateTime(createdAt),
      };
}
