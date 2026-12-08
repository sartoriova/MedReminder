import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_occurrence.dart';

/// Cartão de medicamento: nome, pessoa, dosagem, próximo horário e estoque.
class MedicationCard extends StatelessWidget {
  const MedicationCard({super.key, required this.overview, this.showMember = true});

  final MedicationOverview overview;
  final bool showMember;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = overview.medication;
    final now = DateTime.now();
    final finished = overview.isFinished(now);
    final ending = overview.isEndingSoon(now);
    final next = overview.nextDose;
    return AppCard(
      onTap: () => context.push('/medications/${m.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(AppColors.formIcon(m.form)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text('${m.dosage} · ${m.formLabel}',
                        style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                  ],
                ),
              ),
              if (showMember) MemberTag(overview.member),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Fact(
                  icon: Icons.schedule_rounded,
                  label: 'Próxima dose',
                  value: finished
                      ? 'Tratamento concluído'
                      : (next == null ? '—' : Fmt.relativeDateTime(next)),
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Fact(
                  icon: Icons.inventory_2_rounded,
                  label: 'Estoque',
                  value: '${Fmt.qty(m.stockQuantity)} ${m.form.unitFor(m.stockQuantity)}',
                  color: m.isLowStock ? AppColors.danger : AppColors.success,
                ),
              ),
            ],
          ),
          if (m.isLowStock || ending) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (m.isLowStock)
                  const Pill(
                    label: 'Estoque baixo',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.danger,
                    background: AppColors.dangerSoft,
                  ),
                if (ending)
                  const Pill(
                    label: 'Tratamento perto do fim',
                    icon: Icons.flag_rounded,
                    color: AppColors.warning,
                    background: AppColors.warningSoft,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value, required this.color});

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 13.5, color: AppColors.textMuted)),
                Text(value,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: color),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
