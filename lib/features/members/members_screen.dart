import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/member.dart';
import '../../state/providers.dart';

/// Tela 6 — Listagem de membros do grupo.
class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider);
    final meds = ref.watch(medicationsProvider((query: '', memberId: null))).value ?? const [];
    final counts = <int, int>{};
    for (final m in meds) {
      counts[m.member.id!] = (counts[m.member.id!] ?? 0) + 1;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Membros')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-members',
        onPressed: () => context.push('/members/new'),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Adicionar'),
      ),
      body: AsyncView<List<Member>>(
        value: members,
        onRetry: () => ref.invalidate(membersProvider),
        builder: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.family_restroom_rounded,
              title: 'Cadastre as pessoas da família',
              message: 'Adicione quem usa medicamentos. Os membros não precisam de login próprio.',
              actionLabel: 'Adicionar membro',
              onAction: () => context.push('/members/new'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
            itemCount: list.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text(
                    '${Fmt.plural(list.length, 'pessoa', 'pessoas')} no grupo',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: AppColors.textMuted),
                  ),
                );
              }
              final m = list[i - 1];
              return MemberCard(member: m, medicationCount: counts[m.id] ?? 0);
            },
          );
        },
      ),
    );
  }
}

class MemberCard extends StatelessWidget {
  const MemberCard({super.key, required this.member, required this.medicationCount});

  final Member member;
  final int medicationCount;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final age = member.ageAt(DateTime.now());
    final details = [
      if (member.relation != null) member.relation!,
      if (age != null) '$age anos',
    ].join(' · ');
    return AppCard(
      onTap: () => context.push('/members/${member.id}'),
      child: Row(
        children: [
          MemberAvatar(member, size: 56),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                if (details.isNotEmpty)
                  Text(details, style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.medication_rounded, size: 18, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Text(
                      medicationCount == 0
                          ? 'Nenhum medicamento'
                          : Fmt.plural(medicationCount, 'medicamento', 'medicamentos'),
                      style: t.bodyMedium?.copyWith(
                          color: AppColors.primaryDark, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 30),
        ],
      ),
    );
  }
}
