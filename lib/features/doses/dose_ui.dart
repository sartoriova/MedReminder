import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_log.dart';
import '../../data/models/dose_occurrence.dart';
import '../../notifications/notification_payload.dart';
import '../../state/app_actions.dart';

DoseRef refOf(DoseOccurrence o) =>
    DoseRef(o.medication.groupId, o.medication.id!, o.scheduledAt);

/// Rota da tela de confirmação de uma dose.
String doseRoute(DoseOccurrence o) =>
    '/dose?m=${o.medication.id}&s=${Uri.encodeComponent(o.scheduledAt.toIso8601String())}';

/// Registra a dose e dá retorno claro ao usuário (com opção de desfazer).
Future<bool> registerDoseWithFeedback(
    BuildContext context, WidgetRef ref, DoseOccurrence o, DoseStatus status) async {
  final actions = ref.read(appActionsProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final r = await actions.registerDose(refOf(o), status);
    if (!context.mounted) return true;
    final msg = switch (status) {
      DoseStatus.taken => '${o.medication.name} registrado como tomado.',
      DoseStatus.postponed =>
        'Dose adiada. Vamos lembrar de novo às ${Fmt.time(r.log!.postponedUntil!)}.',
      DoseStatus.missed => 'Dose registrada como esquecida.',
    };
    showSuccess(context, msg,
        action: SnackBarAction(
          label: 'DESFAZER',
          textColor: const Color(0xFF8BE0B5),
          onPressed: () => actions.undoDose(refOf(o)),
        ));
    if (r.lowStockReached) {
      final m = r.medication;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.inventory_2_rounded, color: AppColors.warning, size: 40),
          title: const Text('Hora de repor o medicamento'),
          content: Text(
              'Restam ${Fmt.qty(m.stockQuantity)} ${m.form.unitFor(m.stockQuantity)} de '
              '${m.name} (${r.member.firstName}). O estoque chegou ao limite mínimo.'),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi')),
          ],
        ),
      );
    }
    return true;
  } catch (e) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// Selo com a situação da dose.
class DoseStatePill extends StatelessWidget {
  const DoseStatePill(this.state, {super.key});
  final OccurrenceState state;

  @override
  Widget build(BuildContext context) => Pill(
        label: state.label,
        icon: AppColors.stateIcon(state),
        color: AppColors.stateColor(state),
        background: AppColors.stateSoft(state),
      );
}

/// Item de dose para listas (cronograma, dashboard, histórico).
class DoseTile extends ConsumerWidget {
  const DoseTile({
    super.key,
    required this.occurrence,
    this.onTap,
    this.showQuickTake = true,
    this.showDate = false,
  });

  final DoseOccurrence occurrence;
  final VoidCallback? onTap;
  final bool showQuickTake;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = occurrence;
    final t = Theme.of(context).textTheme;
    final color = AppColors.stateColor(o.state);
    final pending = o.state.isPending && o.state != OccurrenceState.upcoming;
    final canQuickTake = showQuickTake &&
        (pending ||
            (o.state == OccurrenceState.upcoming &&
                o.scheduledAt.difference(DateTime.now()).inMinutes <= 120));
    final m = o.medication;
    String? sub;
    if (o.state == OccurrenceState.taken && o.log?.confirmedAt != null) {
      sub = 'Tomada às ${Fmt.time(o.log!.confirmedAt!)}';
    } else if (o.state == OccurrenceState.postponed && o.log?.postponedUntil != null) {
      sub = 'Adiada para ${Fmt.time(o.log!.postponedUntil!)}';
    } else if (o.state == OccurrenceState.missed && (o.log?.automatic ?? o.log == null)) {
      sub = 'Sem confirmação';
    }

    return Semantics(
      button: true,
      label: '${m.name} ${m.dosage}, ${o.member.firstName}, '
          '${Fmt.relativeDateTime(o.scheduledAt)}, ${o.state.label}',
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        borderColor: pending ? color.withValues(alpha: 0.5) : null,
        child: Row(
          children: [
            // Coluna do horário
            Container(
              width: 72,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.stateSoft(o.state),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(Fmt.time(o.scheduledAt),
                      style: t.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800, color: color, fontSize: 19)),
                  if (showDate)
                    Text(Fmt.shortDate(o.scheduledAt),
                        style: t.labelSmall?.copyWith(color: color))
                  else
                    Icon(AppColors.stateIcon(o.state), color: color, size: 20),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${m.name} ${m.dosage}',
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      MemberTag(o.member),
                      Text('${Fmt.qty(m.doseAmount)} ${m.form.unitFor(m.doseAmount)}',
                          style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
                    ],
                  ),
                  if (sub != null) ...[
                    const SizedBox(height: 4),
                    Text(sub, style: t.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (canQuickTake)
              Tooltip(
                message: 'Registrar como tomada',
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: const Size(56, 56),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => registerDoseWithFeedback(context, ref, o, DoseStatus.taken),
                  child: const Icon(Icons.check_rounded, size: 28),
                ),
              )
            else
              DoseStatePill(o.state),
          ],
        ),
      ),
    );
  }
}
