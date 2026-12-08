import 'dart:math' as math;

import '../../core/errors/app_exception.dart';
import '../../core/utils/date_utils.dart';
import '../../data/db/app_database.dart';
import '../../data/models/dose_log.dart';
import '../../data/models/dose_occurrence.dart';
import '../../data/models/dose_schedule.dart';
import '../../data/models/medication.dart';
import '../../data/models/member.dart';
import '../../data/models/stock_movement.dart';
import '../../data/repositories/dose_log_repository.dart';
import '../../data/repositories/medication_repository.dart';
import '../../data/repositories/member_repository.dart';
import 'schedule_generator.dart';

/// Resultado de um registro de dose.
class DoseActionResult {
  const DoseActionResult({
    required this.medication,
    required this.member,
    required this.log,
    required this.stockBefore,
    this.lowStockReached = false,
  });

  /// Medicamento já com o estoque atualizado.
  final Medication medication;
  final Member member;
  final DoseLog? log;
  final double stockBefore;

  /// `true` quando esta ação fez o estoque atingir o limite mínimo.
  final bool lowStockReached;
}

/// Cronograma, registro de doses e histórico.
///
/// Regras principais:
/// - Uma dose adiada NÃO conta como tomada até ser confirmada.
/// - O estoque só é descontado quando a dose é efetivamente tomada; ao mudar
///   uma dose de "tomada" para outra situação, o valor descontado é devolvido.
/// - Doses sem registro passam a "esquecidas" após a tolerância configurada.
class DoseService {
  DoseService(this._db, this._meds, this._members, this._logs,
      [this._gen = const ScheduleGenerator()]);

  final AppDatabase _db;
  final MedicationRepository _meds;
  final MemberRepository _members;
  final DoseLogRepository _logs;
  final ScheduleGenerator _gen;

  /// Não é permitido registrar doses com mais de 2h de antecedência.
  static const earlyWindow = Duration(hours: 2);

  /// Até quantos dias para trás a marcação automática de esquecidas olha.
  static const reconcileLookbackDays = 30;

  static OccurrenceState stateFor(
      DateTime scheduledAt, DoseLog? log, DateTime now, Duration tolerance) {
    if (log != null) {
      return switch (log.status) {
        DoseStatus.taken => OccurrenceState.taken,
        DoseStatus.missed => OccurrenceState.missed,
        DoseStatus.postponed => OccurrenceState.postponed,
      };
    }
    if (scheduledAt.isAfter(now)) return OccurrenceState.upcoming;
    if (now.difference(scheduledAt) <= tolerance) return OccurrenceState.overdue;
    return OccurrenceState.missed;
  }

  /// Monta o cronograma do período, combinando programação e registros.
  Future<List<DoseOccurrence>> occurrences(
    int groupId,
    DateTime from,
    DateTime to, {
    int? memberId,
    int? medicationId,
    required DateTime now,
    required Duration tolerance,
  }) async {
    final members = {for (final m in await _members.list(groupId)) m.id!: m};
    var meds = await _meds.list(groupId, memberId: memberId);
    if (medicationId != null) meds = meds.where((m) => m.id == medicationId).toList();
    final schedules = await _meds.schedulesForGroup(groupId);
    final logs = await _logs.range(groupId, from, to,
        memberId: memberId, medicationId: medicationId);
    final byKey = {for (final l in logs) _key(l.medicationId, l.scheduledAt): l};

    final result = <DoseOccurrence>[];
    for (final med in meds) {
      final member = members[med.memberId];
      if (member == null) continue;
      final s = schedules[med.id];
      if (s != null && med.active) {
        for (final at in _gen.occurrences(s, from, to)) {
          final log = byKey.remove(_key(med.id!, at));
          if (log == null && !_isTracked(s, at)) continue;
          result.add(DoseOccurrence(
            medication: med,
            member: member,
            scheduledAt: at,
            log: log,
            state: stateFor(at, log, now, tolerance),
          ));
        }
      }
    }
    // Registros que não batem mais com a programação atual (ex.: horário alterado)
    // continuam aparecendo para manter o histórico fiel.
    final medsById = {for (final m in meds) m.id!: m};
    for (final log in byKey.values) {
      final med = medsById[log.medicationId];
      final member = members[log.memberId];
      if (med == null || member == null) continue;
      result.add(DoseOccurrence(
        medication: med,
        member: member,
        scheduledAt: log.scheduledAt,
        log: log,
        state: stateFor(log.scheduledAt, log, now, tolerance),
      ));
    }
    result.sort((a, b) {
      final c = a.scheduledAt.compareTo(b.scheduledAt);
      return c != 0 ? c : a.medication.name.compareTo(b.medication.name);
    });
    return result;
  }

  bool _isTracked(DoseSchedule s, DateTime at) =>
      s.trackingFrom == null || !at.isBefore(s.trackingFrom!);

  /// Uma dose específica (para a tela de confirmação).
  Future<DoseOccurrence> occurrence(int groupId, int medicationId, DateTime scheduledAt,
      {required DateTime now, required Duration tolerance}) async {
    final list = await occurrences(groupId, scheduledAt, scheduledAt,
        medicationId: medicationId, now: now, tolerance: tolerance);
    if (list.isNotEmpty) return list.first;
    // Dose ainda não acompanhada (antes de tracking_from): monta a partir da programação.
    final med = await _meds.find(groupId, medicationId);
    final schedule = med == null ? null : await _meds.schedule(medicationId);
    if (med == null || schedule == null || !_gen.isOccurrence(schedule, scheduledAt)) {
      throw const NotFoundException('Dose não encontrada.');
    }
    final member = await _members.find(groupId, med.memberId);
    if (member == null) throw const NotFoundException('Membro não encontrado.');
    return DoseOccurrence(
      medication: med,
      member: member,
      scheduledAt: scheduledAt,
      state: stateFor(scheduledAt, null, now, tolerance),
    );
  }

  /// Registra a situação de uma dose (tomada, adiada ou esquecida).
  Future<DoseActionResult> register({
    required int groupId,
    required int medicationId,
    required DateTime scheduledAt,
    required DoseStatus status,
    DateTime? now,
    int snoozeMinutes = 15,
    DateTime? takenAt,
  }) async {
    final t = now ?? DateTime.now();
    if (scheduledAt.isAfter(t.add(earlyWindow))) {
      throw const BusinessRuleException(
          'Ainda não é possível registrar esta dose. Ela poderá ser registrada até 2 horas antes do horário.');
    }
    final result = await _db.transaction((txn) async {
      final med = await _meds.find(groupId, medicationId, ex: txn);
      if (med == null) throw const NotFoundException('Medicamento não encontrado.');
      final member = await _members.find(groupId, med.memberId, ex: txn);
      if (member == null) throw const NotFoundException('Membro não encontrado.');
      final existing = await _logs.find(groupId, medicationId, scheduledAt, ex: txn);
      if (existing == null) {
        final s = await _meds.schedule(medicationId, ex: txn);
        if (s == null || !_gen.isOccurrence(s, scheduledAt)) {
          throw const BusinessRuleException('Este horário não faz parte do cronograma.');
        }
      }

      final wasTaken = existing?.status == DoseStatus.taken;
      final prevDeducted = existing?.stockDeducted ?? 0;
      var stock = med.stockQuantity;
      var deducted = 0.0;
      var lowReached = false;

      if (status == DoseStatus.taken) {
        if (wasTaken) {
          deducted = prevDeducted;
        } else {
          deducted = math.min(med.doseAmount, stock);
          stock = _round(stock - deducted);
          lowReached = med.stockQuantity > med.stockMinimum && stock <= med.stockMinimum;
          if (deducted > 0) {
            await _meds.insertMovement(
                StockMovement(
                  medicationId: medicationId,
                  delta: -deducted,
                  quantityAfter: stock,
                  reason: StockReason.dose,
                  note: 'Dose das ${_hhmm(scheduledAt)} de ${_ddmm(scheduledAt)}',
                  createdAt: t,
                ),
                ex: txn);
          }
        }
      } else if (wasTaken && prevDeducted > 0) {
        stock = _round(stock + prevDeducted);
        await _meds.insertMovement(
            StockMovement(
              medicationId: medicationId,
              delta: prevDeducted,
              quantityAfter: stock,
              reason: StockReason.doseReverted,
              note: 'Dose das ${_hhmm(scheduledAt)} de ${_ddmm(scheduledAt)}',
              createdAt: t,
            ),
            ex: txn);
      }
      if (stock != med.stockQuantity) {
        await _meds.setStockFields(groupId, medicationId, quantity: stock, ex: txn);
      }

      final log = DoseLog(
        id: existing?.id,
        groupId: groupId,
        medicationId: medicationId,
        memberId: med.memberId,
        scheduledAt: scheduledAt,
        status: status,
        confirmedAt: status == DoseStatus.taken
            ? (wasTaken ? existing!.confirmedAt : (takenAt ?? t))
            : null,
        postponedUntil:
            status == DoseStatus.postponed ? t.add(Duration(minutes: snoozeMinutes)) : null,
        automatic: false,
        stockDeducted: status == DoseStatus.taken ? deducted : 0,
        updatedAt: t,
      );
      await _logs.upsert(log, ex: txn);
      return DoseActionResult(
        medication: med.copyWith(stockQuantity: stock),
        member: member,
        log: log,
        stockBefore: med.stockQuantity,
        lowStockReached: lowReached,
      );
    });
    _db.notifyChanged();
    return result;
  }

  /// Desfaz o registro (volta a dose para pendente) e devolve o estoque, se for o caso.
  Future<void> undo(int groupId, int medicationId, DateTime scheduledAt) async {
    await _db.transaction((txn) async {
      final existing = await _logs.find(groupId, medicationId, scheduledAt, ex: txn);
      if (existing == null) return;
      if (existing.status == DoseStatus.taken && existing.stockDeducted > 0) {
        final med = await _meds.find(groupId, medicationId, ex: txn);
        if (med != null) {
          final stock = _round(med.stockQuantity + existing.stockDeducted);
          await _meds.setStockFields(groupId, medicationId, quantity: stock, ex: txn);
          await _meds.insertMovement(
              StockMovement(
                medicationId: medicationId,
                delta: existing.stockDeducted,
                quantityAfter: stock,
                reason: StockReason.doseReverted,
                note: 'Registro desfeito',
                createdAt: DateTime.now(),
              ),
              ex: txn);
        }
      }
      await _logs.delete(groupId, medicationId, scheduledAt, ex: txn);
    });
    _db.notifyChanged();
  }

  /// Grava como "esquecidas" as doses vencidas sem registro e as adiadas que
  /// não foram confirmadas dentro da tolerância. Retorna quantas foram marcadas.
  Future<int> reconcileMissed(int groupId,
      {required DateTime now, required Duration tolerance}) async {
    final cutoff = now.subtract(tolerance);
    final lookback = addDays(dateOnly(now), -reconcileLookbackDays);
    final meds = await _meds.list(groupId, onlyActive: true);
    final schedules = await _meds.schedulesForGroup(groupId);
    var count = 0;
    await _db.transaction((txn) async {
      for (final med in meds) {
        final s = schedules[med.id];
        if (s == null) continue;
        var from = lookback;
        if (s.trackingFrom != null && s.trackingFrom!.isAfter(from)) from = s.trackingFrom!;
        for (final at in _gen.occurrences(s, from, cutoff)) {
          final inserted = await _logs.insertIfAbsent(
            DoseLog(
              groupId: groupId,
              medicationId: med.id!,
              memberId: med.memberId,
              scheduledAt: at,
              status: DoseStatus.missed,
              automatic: true,
              updatedAt: now,
            ),
            ex: txn,
          );
          if (inserted) count++;
        }
      }
      for (final p in await _logs.postponed(groupId, ex: txn)) {
        final until = p.postponedUntil ?? p.scheduledAt;
        if (until.add(tolerance).isBefore(now)) {
          await _logs.upsert(
            DoseLog(
              id: p.id,
              groupId: p.groupId,
              medicationId: p.medicationId,
              memberId: p.memberId,
              scheduledAt: p.scheduledAt,
              status: DoseStatus.missed,
              automatic: true,
              updatedAt: now,
            ),
            ex: txn,
          );
          count++;
        }
      }
    });
    if (count > 0) _db.notifyChanged();
    return count;
  }

  static String _key(int medId, DateTime at) => '$medId|${toDbDateTime(at)}';
  static double _round(double v) => (v * 1000).roundToDouble() / 1000;
  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  static String _ddmm(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}
