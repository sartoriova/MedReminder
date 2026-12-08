import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../domain/services/medication_service.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';
import '../doses/dose_ui.dart';
import '../stock/stock_sheet.dart';

/// Tela 10 — Detalhes do medicamento.
class MedicationDetailScreen extends ConsumerWidget {
  const MedicationDetailScreen({super.key, required this.medicationId});
  final int medicationId;

  Future<void> _delete(BuildContext context, WidgetRef ref, MedicationDetail d) async {
    final ok = await confirmDialog(
      context,
      title: 'Excluir ${d.medication.name}?',
      message: 'O medicamento de ${d.member.firstName}, seus lembretes e todo o histórico de '
          'doses serão excluídos. Esta ação não pode ser desfeita.',
      confirmLabel: 'Excluir',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(appActionsProvider).deleteMedication(medicationId);
      if (context.mounted) {
        showSuccess(context, '${d.medication.name} foi excluído.');
        context.pop();
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(medicationDetailProvider(medicationId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medicamento'),
        actions: [
          if (detail.hasValue) ...[
            IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => context.push('/medications/$medicationId/edit'),
            ),
            IconButton(
              tooltip: 'Excluir',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(context, ref, detail.requireValue),
            ),
          ],
        ],
      ),
      body: AsyncView<MedicationDetail>(
        value: detail,
        onRetry: () => ref.invalidate(medicationDetailProvider(medicationId)),
        builder: (d) => _Body(d: d),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.d});
  final MedicationDetail d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final m = d.medication;
    final s = d.schedule;
    final now = DateTime.now();
    final upcoming = ref.watch(medicationUpcomingProvider(m.id!));
    final settings = ref.watch(currentSettingsProvider);

    // Progresso do tratamento.
    double? progress;
    String? progressText;
    if (s?.endDate != null) {
      final total = s!.durationDays!;
      final elapsed = (dateOnly(now).difference(dateOnly(s.startDate)).inDays + 1).clamp(0, total);
      progress = elapsed / total;
      final left = dateOnly(s.endDate!).difference(dateOnly(now)).inDays;
      progressText = left < 0
          ? 'Tratamento concluído em ${Fmt.date(s.endDate!)}'
          : left == 0
              ? 'Último dia de tratamento'
              : 'Dia $elapsed de $total · faltam ${Fmt.plural(left, 'dia', 'dias')}';
    }
    final endingSoon = s?.endDate != null &&
        dateOnly(s!.endDate!).difference(dateOnly(now)).inDays >= 0 &&
        dateOnly(s.endDate!).difference(dateOnly(now)).inDays < settings.endingSoonDays;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(AppColors.formIcon(m.form), size: 64),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.name, style: t.headlineSmall),
                        Text('${m.dosage} · ${m.formLabel}',
                            style: t.bodyLarge?.copyWith(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 28),
              InkWell(
                onTap: () => context.push('/members/${d.member.id}'),
                borderRadius: BorderRadius.circular(12),
                child: Row(
                  children: [
                    MemberAvatar(d.member, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Quem usa', style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
                          Text(d.member.name, style: t.titleMedium),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                  ],
                ),
              ),
              InfoRow(
                icon: Icons.exposure_neg_1_rounded,
                label: 'Quantidade por dose',
                value: '${Fmt.qty(m.doseAmount)} ${m.form.unitFor(m.doseAmount)}',
              ),
              if (m.instructions != null)
                InfoRow(icon: Icons.sticky_note_2_rounded, label: 'Observações', value: m.instructions!),
            ],
          ),
        ),
        if (m.isLowStock) ...[
          const SizedBox(height: 12),
          InfoBanner.danger(
            title: 'Estoque baixo',
            message: 'Restam ${Fmt.qty(m.stockQuantity)} ${m.form.unitFor(m.stockQuantity)}. '
                'É necessário repor o medicamento.',
          ),
        ],
        if (endingSoon) ...[
          const SizedBox(height: 12),
          InfoBanner.warning(
            title: 'Tratamento perto do fim',
            message: 'O tratamento termina em ${Fmt.date(s.endDate!)}.',
          ),
        ],
        const SectionHeader('Tratamento'),
        AppCard(
          child: s == null
              ? const Text('Sem programação de horários.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InfoRow(icon: Icons.repeat_rounded, label: 'Frequência', value: s.summary),
                    InfoRow(
                      icon: Icons.event_rounded,
                      label: 'Período',
                      value: s.endDate == null
                          ? 'Desde ${Fmt.date(s.startDate)} · uso contínuo'
                          : '${Fmt.date(s.startDate)} a ${Fmt.date(s.endDate!)} '
                              '(${Fmt.plural(s.durationDays!, 'dia', 'dias')})',
                    ),
                    if (d.totalDoses != null)
                      InfoRow(
                          icon: Icons.format_list_numbered_rounded,
                          label: 'Total de doses',
                          value: '${d.totalDoses}'),
                    InfoRow(
                      icon: Icons.alarm_rounded,
                      label: 'Próxima dose',
                      value: d.nextDose == null ? 'Nenhuma' : Fmt.relativeDateTime(d.nextDose!),
                    ),
                    if (progress != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 10,
                          backgroundColor: AppColors.primarySoft,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(progressText!, style: t.bodyMedium),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/medications/${m.id}/schedule'),
                      icon: const Icon(Icons.edit_calendar_rounded),
                      label: const Text('Configurar horários'),
                    ),
                  ],
                ),
        ),
        const SectionHeader('Estoque'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${Fmt.qty(m.stockQuantity)} ${m.form.unitFor(m.stockQuantity)}',
                            style: t.headlineMedium?.copyWith(
                                color: m.isLowStock ? AppColors.danger : AppColors.text)),
                        Text(
                            'Mínimo: ${Fmt.qty(m.stockMinimum)} · '
                            'dá para ${Fmt.plural(m.dosesRemaining, 'dose', 'doses')}',
                            style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => showStockSheet(context, m),
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Atualizar'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: () => context.push('/home/stock?med=${m.id}'),
                icon: const Icon(Icons.receipt_long_rounded),
                label: const Text('Ver movimentações'),
              ),
            ],
          ),
        ),
        SectionHeader(
          'Hoje e amanhã',
          actionLabel: 'Histórico',
          onAction: () => context.push('/home/history?med=${m.id}'),
        ),
        upcoming.when(
          data: (list) => list.isEmpty
              ? const AppCard(child: Text('Nenhuma dose programada para hoje ou amanhã.'))
              : Column(
                  children: [
                    for (final o in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DoseTile(
                          occurrence: o,
                          showDate: !isSameDay(o.scheduledAt, now),
                          onTap: () => context.push(doseRoute(o)),
                        ),
                      ),
                  ],
                ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('$e'),
        ),
      ],
    );
  }
}
