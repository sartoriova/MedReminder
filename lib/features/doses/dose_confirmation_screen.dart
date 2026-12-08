import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_log.dart';
import '../../data/models/dose_occurrence.dart';
import '../../notifications/notification_payload.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';
import 'dose_ui.dart';

/// Tela 14 — Confirmação de dose: grandes botões Tomei / Adiar / Esqueci.
/// Aberta ao tocar na notificação ou em uma dose do cronograma.
class DoseConfirmationScreen extends ConsumerStatefulWidget {
  const DoseConfirmationScreen({super.key, required this.medicationId, required this.scheduledAt});

  final int medicationId;
  final DateTime scheduledAt;

  @override
  ConsumerState<DoseConfirmationScreen> createState() => _DoseConfirmationScreenState();
}

class _DoseConfirmationScreenState extends ConsumerState<DoseConfirmationScreen> {
  bool _busy = false;

  DoseRef get _ref =>
      DoseRef(ref.read(groupIdProvider), widget.medicationId, widget.scheduledAt);

  Future<void> _register(DoseOccurrence o, DoseStatus status) async {
    setState(() => _busy = true);
    final ok = await registerDoseWithFeedback(context, ref, o, status);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && context.canPop()) context.pop();
  }

  Future<void> _undo() async {
    setState(() => _busy = true);
    try {
      await ref.read(appActionsProvider).undoDose(_ref);
      if (mounted) showSuccess(context, 'Registro desfeito. A dose voltou a ficar pendente.');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupId = ref.watch(groupIdProvider);
    final value = ref.watch(
        doseOccurrenceProvider(DoseRef(groupId, widget.medicationId, widget.scheduledAt)));
    final snooze = ref.watch(currentSettingsProvider).snoozeMinutes;
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmar dose')),
      body: AsyncView<DoseOccurrence>(
        value: value,
        onRetry: () => ref.invalidate(doseOccurrenceProvider),
        builder: (o) => _content(context, o, snooze),
      ),
    );
  }

  Widget _content(BuildContext context, DoseOccurrence o, int snooze) {
    final t = Theme.of(context).textTheme;
    final m = o.medication;
    final registered = o.log != null;
    final tooEarly = o.scheduledAt.isAfter(DateTime.now().add(const Duration(hours: 2)));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        AppCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              IconBadge(AppColors.formIcon(m.form), size: 76),
              const SizedBox(height: 16),
              Text(m.name, style: t.headlineMedium, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('${m.dosage} · ${Fmt.qty(m.doseAmount)} ${m.form.unitFor(m.doseAmount)}',
                  style: t.titleMedium?.copyWith(color: AppColors.textMuted),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  MemberAvatar(o.member, size: 40),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text('Para ${o.member.name}',
                        style: t.titleMedium, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              const Divider(height: 36),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.schedule_rounded, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(Fmt.relativeDateTime(o.scheduledAt), style: t.titleMedium),
                ],
              ),
              const SizedBox(height: 12),
              DoseStatePill(o.state),
              if (o.state == OccurrenceState.postponed && o.log?.postponedUntil != null) ...[
                const SizedBox(height: 8),
                Text('Novo lembrete às ${Fmt.time(o.log!.postponedUntil!)}',
                    style: t.bodyMedium?.copyWith(color: AppColors.warning)),
              ],
              if (o.state == OccurrenceState.taken && o.log?.confirmedAt != null) ...[
                const SizedBox(height: 8),
                Text('Confirmada às ${Fmt.time(o.log!.confirmedAt!)}',
                    style: t.bodyMedium?.copyWith(color: AppColors.success)),
              ],
              if (m.instructions != null) ...[
                const SizedBox(height: 16),
                InfoBanner(message: m.instructions!, icon: Icons.sticky_note_2_rounded),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (m.isLowStock)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: InfoBanner.warning(
              message: 'Estoque baixo: restam ${Fmt.qty(m.stockQuantity)} '
                  '${m.form.unitFor(m.stockQuantity)}.',
            ),
          ),
        if (tooEarly)
          const InfoBanner(
              message: 'Esta dose poderá ser registrada a partir de 2 horas antes do horário.')
        else ...[
          Text(registered ? 'Alterar registro' : 'O que aconteceu com esta dose?',
              style: t.titleLarge),
          const SizedBox(height: 12),
          _BigAction(
            icon: Icons.check_circle_rounded,
            label: 'Tomei',
            description: 'Registra a dose e desconta do estoque',
            color: AppColors.success,
            selected: o.state == OccurrenceState.taken,
            onTap: _busy || o.state == OccurrenceState.taken
                ? null
                : () => _register(o, DoseStatus.taken),
          ),
          const SizedBox(height: 12),
          _BigAction(
            icon: Icons.snooze_rounded,
            label: 'Adiar $snooze minutos',
            description: 'Lembraremos novamente; não conta como tomada',
            color: AppColors.warning,
            selected: false,
            onTap: _busy || o.state == OccurrenceState.taken
                ? null
                : () => _register(o, DoseStatus.postponed),
          ),
          const SizedBox(height: 12),
          _BigAction(
            icon: Icons.cancel_rounded,
            label: 'Esqueci / não tomei',
            description: 'Registra como esquecida; o estoque não é alterado',
            color: AppColors.danger,
            selected: o.state == OccurrenceState.missed && registered,
            onTap: _busy || (o.state == OccurrenceState.missed && registered)
                ? null
                : () => _register(o, DoseStatus.missed),
          ),
          if (registered) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _busy ? null : _undo,
              icon: const Icon(Icons.undo_rounded),
              label: const Text('Desfazer registro'),
            ),
          ],
        ],
      ],
    );
  }
}

class _BigAction extends StatelessWidget {
  const _BigAction({
    required this.icon,
    required this.label,
    required this.description,
    required this.color,
    required this.onTap,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final String description;
  final Color color;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final disabled = onTap == null && !selected;
    return Opacity(
      opacity: disabled ? 0.45 : 1,
      child: AppCard(
        onTap: onTap,
        color: selected ? color.withValues(alpha: 0.1) : null,
        borderColor: selected ? color : color.withValues(alpha: 0.35),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          children: [
            Icon(icon, color: color, size: 40),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: t.titleLarge?.copyWith(color: color, fontWeight: FontWeight.w800)),
                  Text(description, style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_rounded, color: color, size: 28),
          ],
        ),
      ),
    );
  }
}
