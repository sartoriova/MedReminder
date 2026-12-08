import '../../core/errors/app_exception.dart';
import '../../data/db/app_database.dart';
import '../../data/models/medication.dart';
import '../../data/models/stock_movement.dart';
import '../../data/repositories/medication_repository.dart';

class StockChange {
  const StockChange({required this.medication, required this.before, this.lowStockReached = false});
  final Medication medication;
  final double before;
  final bool lowStockReached;
}

/// Controle de estoque individual por medicamento.
class StockService {
  StockService(this._db, this._meds);
  final AppDatabase _db;
  final MedicationRepository _meds;

  /// Define a quantidade disponível (contagem manual).
  Future<StockChange> setQuantity(int groupId, int medicationId, double quantity,
      {String? note}) =>
      _change(groupId, medicationId, (m) => quantity, StockReason.adjustment, note);

  /// Soma uma reposição (compra) ao estoque.
  Future<StockChange> restock(int groupId, int medicationId, double amount, {String? note}) {
    if (amount <= 0) {
      throw const ValidationException('Informe uma quantidade maior que zero.');
    }
    return _change(groupId, medicationId, (m) => m.stockQuantity + amount,
        StockReason.restock, note);
  }

  Future<void> setMinimum(int groupId, int medicationId, double minimum) async {
    if (minimum < 0) throw const ValidationException('O limite mínimo não pode ser negativo.');
    final med = await _meds.find(groupId, medicationId);
    if (med == null) throw const NotFoundException('Medicamento não encontrado.');
    await _meds.setStockFields(groupId, medicationId,
        quantity: med.stockQuantity, minimum: minimum);
    _db.notifyChanged();
  }

  Future<List<StockMovement>> movements(int groupId, int medicationId) =>
      _meds.movements(groupId, medicationId);

  Future<List<Medication>> lowStock(int groupId) async =>
      (await _meds.list(groupId, onlyActive: true)).where((m) => m.isLowStock).toList();

  Future<StockChange> _change(int groupId, int medicationId,
      double Function(Medication) compute, StockReason reason, String? note) async {
    final result = await _db.transaction((txn) async {
      final med = await _meds.find(groupId, medicationId, ex: txn);
      if (med == null) throw const NotFoundException('Medicamento não encontrado.');
      final after = (compute(med) * 1000).roundToDouble() / 1000;
      if (after < 0) throw const ValidationException('O estoque não pode ficar negativo.');
      if (after > 100000) throw const ValidationException('Quantidade muito alta.');
      await _meds.setStockFields(groupId, medicationId, quantity: after, ex: txn);
      if (after != med.stockQuantity) {
        await _meds.insertMovement(
          StockMovement(
            medicationId: medicationId,
            delta: after - med.stockQuantity,
            quantityAfter: after,
            reason: reason,
            note: (note?.trim().isEmpty ?? true) ? null : note!.trim(),
            createdAt: DateTime.now(),
          ),
          ex: txn,
        );
      }
      return StockChange(
        medication: med.copyWith(stockQuantity: after),
        before: med.stockQuantity,
        lowStockReached: med.stockQuantity > med.stockMinimum && after <= med.stockMinimum,
      );
    });
    _db.notifyChanged();
    return result;
  }
}
