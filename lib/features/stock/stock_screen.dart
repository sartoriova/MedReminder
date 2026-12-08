import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_occurrence.dart';
import '../../data/models/stock_movement.dart';
import '../../state/providers.dart';
import 'stock_sheet.dart';

/// Tela 16 — Controle de estoque.
class StockScreen extends ConsumerWidget {
  const StockScreen({super.key, this.focusMedicationId});
  final int? focusMedicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meds = ref.watch(medicationsProvider((query: '', memberId: null)));
    return Scaffold(
      appBar: AppBar(title: const Text('Estoque')),
      body: AsyncView<List<MedicationOverview>>(
        value: meds,
        onRetry: () => ref.invalidate(medicationsProvider),
        builder: (all) {
          if (all.isEmpty) {
            return const EmptyState(
              icon: Icons.inventory_2_rounded,
              title: 'Nenhum medicamento',
              message: 'Cadastre medicamentos para controlar o estoque.',
            );
          }
          final list = [...all]..sort((a, b) {
              if (a.medication.id == focusMedicationId) return -1;
              if (b.medication.id == focusMedicationId) return 1;
              final la = a.medication.isLowStock ? 0 : 1;
              final lb = b.medication.isLowStock ? 0 : 1;
              return la != lb ? la - lb : a.medication.name.compareTo(b.medication.name);
            });
          final low = all.where((o) => o.medication.isLowStock).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              if (low > 0)
                InfoBanner.danger(
                  title: 'Atenção',
                  message: '${Fmt.plural(low, 'medicamento precisa', 'medicamentos precisam')} '
                      'de reposição.',
                )
              else
                const InfoBanner(
                  icon: Icons.check_circle_rounded,
                  color: AppColors.success,
                  background: AppColors.successSoft,
                  message: 'Todos os estoques estão acima do limite mínimo.',
                ),
              const SizedBox(height: 12),
              for (final o in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _StockCard(o: o, expanded: o.medication.id == focusMedicationId),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StockCard extends ConsumerStatefulWidget {
  const _StockCard({required this.o, this.expanded = false});
  final MedicationOverview o;
  final bool expanded;

  @override
  ConsumerState<_StockCard> createState() => _StockCardState();
}

class _StockCardState extends ConsumerState<_StockCard> {
  late bool _expanded = widget.expanded;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = widget.o.medication;
    final low = m.isLowStock;
    // Barra: escala até o maior entre estoque e 3x o mínimo.
    final scale = [m.stockQuantity, m.stockMinimum * 3, 1.0].reduce((a, b) => a > b ? a : b);
    final color = low ? AppColors.danger : AppColors.success;
    return AppCard(
      borderColor: low ? AppColors.danger.withValues(alpha: 0.4) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(AppColors.formIcon(m.form), size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m.name} ${m.dosage}',
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    MemberTag(widget.o.member),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Fmt.qty(m.stockQuantity), style: t.headlineMedium?.copyWith(color: color)),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(m.form.unitFor(m.stockQuantity), style: t.bodyLarge),
              ),
              const Spacer(),
              Pill(
                label: low ? 'Repor' : 'OK',
                icon: low ? Icons.warning_amber_rounded : Icons.check_rounded,
                color: color,
                background: low ? AppColors.dangerSoft : AppColors.successSoft,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            label: 'Estoque ${Fmt.qty(m.stockQuantity)}, mínimo ${Fmt.qty(m.stockMinimum)}',
            excludeSemantics: true,
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              return SizedBox(
                height: 22,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 6,
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                            color: AppColors.chartGrid, borderRadius: BorderRadius.circular(5)),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 6,
                      child: Container(
                        width: (m.stockQuantity / scale).clamp(0, 1) * w,
                        height: 10,
                        decoration:
                            BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
                      ),
                    ),
                    if (m.stockMinimum > 0)
                      Positioned(
                        left: ((m.stockMinimum / scale).clamp(0, 1) * w - 1).clamp(0, w - 2),
                        top: 0,
                        child: Container(width: 2, height: 22, color: AppColors.text),
                      ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Text(
            'Mínimo ${Fmt.qty(m.stockMinimum)} · dá para ${Fmt.plural(m.dosesRemaining, 'dose', 'doses')}',
            style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showStockSheet(context, m),
                  icon: const Icon(Icons.edit_rounded),
                  label: const Text('Atualizar'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: _expanded ? 'Ocultar movimentações' : 'Ver movimentações',
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(_expanded ? Icons.expand_less_rounded : Icons.receipt_long_rounded),
              ),
            ],
          ),
          if (_expanded) _Movements(medicationId: m.id!, unit: m.form.unitPlural),
        ],
      ),
    );
  }
}

class _Movements extends ConsumerWidget {
  const _Movements({required this.medicationId, required this.unit});
  final int medicationId;
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final mv = ref.watch(stockMovementsProvider(medicationId));
    return mv.when(
      data: (list) => list.isEmpty
          ? const Padding(
              padding: EdgeInsets.only(top: 12), child: Text('Nenhuma movimentação ainda.'))
          : Column(
              children: [
                const Divider(height: 24),
                for (final StockMovement x in list.take(15))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(x.delta >= 0 ? Icons.add_circle_rounded : Icons.remove_circle_rounded,
                            color: x.delta >= 0 ? AppColors.success : AppColors.textMuted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(x.reason.label, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                              Text(
                                  '${Fmt.dateTime(x.createdAt)}${x.note == null ? '' : ' · ${x.note}'}',
                                  style: t.bodySmall?.copyWith(color: AppColors.textMuted)),
                            ],
                          ),
                        ),
                        Text('${x.delta >= 0 ? '+' : ''}${Fmt.qty(x.delta)}',
                            style: t.titleMedium?.copyWith(
                                color: x.delta >= 0 ? AppColors.success : AppColors.text)),
                      ],
                    ),
                  ),
              ],
            ),
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('$e'),
    );
  }
}
