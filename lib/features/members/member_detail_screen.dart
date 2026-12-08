import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/member.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';
import '../doses/dose_ui.dart';
import '../medications/medication_card.dart';

/// Detalhes do membro: medicamentos, doses de hoje e adesão individual.
class MemberDetailScreen extends ConsumerWidget {
  const MemberDetailScreen({super.key, required this.memberId});

  final int memberId;

  Future<void> _delete(BuildContext context, WidgetRef ref, Member m) async {
    final count =
        await ref.read(memberServiceProvider).medicationCount(ref.read(groupIdProvider), m.id!);
    if (!context.mounted) return;
    final ok = await confirmDialog(
      context,
      title: 'Remover ${m.firstName}?',
      message: count == 0
          ? '${m.name} será removido(a) do grupo.'
          : '${m.name} será removido(a) do grupo junto com '
              '${Fmt.plural(count, 'medicamento', 'medicamentos')} e todo o histórico de doses. '
              'Esta ação não pode ser desfeita.',
      confirmLabel: 'Remover',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(appActionsProvider).deleteMember(m.id!);
      if (context.mounted) {
        showSuccess(context, '${m.firstName} foi removido(a) do grupo.');
        context.pop();
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(memberProvider(memberId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Membro'),
        actions: [
          if (member.hasValue) ...[
            IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => context.push('/members/$memberId/edit'),
            ),
            IconButton(
              tooltip: 'Remover membro',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(context, ref, member.requireValue),
            ),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-member-med',
        onPressed: () => context.push('/medications/new?member=$memberId'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Medicamento'),
      ),
      body: AsyncView<Member>(
        value: member,
        onRetry: () => ref.invalidate(memberProvider(memberId)),
        builder: (m) => _Body(member: m),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.member});
  final Member member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final meds = ref.watch(medicationsProvider((query: '', memberId: member.id)));
    final today = ref.watch(dayScheduleProvider((day: dateOnly(DateTime.now()), memberId: member.id)));
    final report = ref.watch(reportProvider((days: 30, memberId: member.id)));
    final age = member.ageAt(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
      children: [
        AppCard(
          child: Row(
            children: [
              MemberAvatar(member, size: 72),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(member.name, style: t.headlineSmall),
                    Text(
                      [
                        if (member.relation != null) member.relation!,
                        if (age != null) '$age anos',
                        if (member.isDemo) 'demonstração',
                      ].join(' · '),
                      style: t.bodyLarge?.copyWith(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (member.notes != null) ...[
          const SizedBox(height: 12),
          InfoBanner(message: member.notes!, icon: Icons.notes_rounded, title: 'Observações'),
        ],
        const SizedBox(height: 12),
        report.when(
          data: (r) {
            final a = r.stats.adherence;
            return AppCard(
              child: Row(
                children: [
                  IconBadge(Icons.insights_rounded,
                      color: a == null
                          ? AppColors.primary
                          : (a >= 0.8 ? AppColors.success : AppColors.warning)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Adesão nos últimos 30 dias',
                            style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                        Text(a == null ? 'Sem doses registradas' : Fmt.percent(a),
                            style: t.headlineSmall),
                        Text(
                            '${r.stats.taken} tomadas · ${r.stats.missed} esquecidas',
                            style: t.bodyMedium),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/reports?member=${member.id}'),
                    child: const Text('Relatório'),
                  ),
                ],
              ),
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
        ),
        const SectionHeader('Doses de hoje'),
        today.when(
          data: (list) => list.isEmpty
              ? const AppCard(child: Text('Nenhuma dose programada para hoje.'))
              : Column(
                  children: [
                    for (final o in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DoseTile(occurrence: o, onTap: () => context.push(doseRoute(o))),
                      ),
                  ],
                ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('$e'),
        ),
        const SectionHeader('Medicamentos'),
        meds.when(
          data: (list) => list.isEmpty
              ? EmptyState(
                  compact: true,
                  icon: Icons.medication_rounded,
                  title: 'Nenhum medicamento',
                  message: 'Cadastre os medicamentos que ${member.firstName} utiliza.',
                )
              : Column(
                  children: [
                    for (final o in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: MedicationCard(overview: o, showMember: false),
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
