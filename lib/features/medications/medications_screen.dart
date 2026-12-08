import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_occurrence.dart';
import '../../state/providers.dart';
import 'medication_card.dart';

/// Tela 8 — Listagem de medicamentos, com busca e filtro por membro.
class MedicationsScreen extends ConsumerStatefulWidget {
  const MedicationsScreen({super.key});

  @override
  ConsumerState<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends ConsumerState<MedicationsScreen> {
  final _search = TextEditingController();
  String _query = '';
  int? _memberId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(membersProvider).value ?? const [];
    final meds = ref.watch(
      medicationsProvider((query: _query, memberId: _memberId)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Medicamentos')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-meds',
        onPressed: () => context.push(
          _memberId == null
              ? '/medications/new'
              : '/medications/new?member=$_memberId',
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar por remédio ou pessoa',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar busca',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (members.length > 1)
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text(
                        'Todos',
                        style: TextStyle(color: Colors.black),
                      ),
                      selected: _memberId == null,
                      onSelected: (_) => setState(() => _memberId = null),
                    ),
                  ),
                  for (final m in members)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: MemberAvatar(m, size: 24),
                        label: Text(
                          m.firstName,
                          style: TextStyle(color: Colors.black),
                        ),
                        selected: _memberId == m.id,
                        onSelected: (s) =>
                            setState(() => _memberId = s ? m.id : null),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: AsyncView<List<MedicationOverview>>(
              value: meds,
              onRetry: () => ref.invalidate(medicationsProvider),
              builder: (list) {
                if (list.isEmpty) {
                  if (_query.isNotEmpty || _memberId != null) {
                    return const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Nada encontrado',
                      message: 'Tente outro nome ou limpe os filtros.',
                    );
                  }
                  if (members.isEmpty) {
                    return EmptyState(
                      icon: Icons.family_restroom_rounded,
                      title: 'Primeiro, cadastre um membro',
                      message:
                          'Todo medicamento pertence a uma pessoa do grupo.',
                      actionLabel: 'Adicionar membro',
                      onAction: () => context.push('/members/new'),
                    );
                  }
                  return EmptyState(
                    icon: Icons.medication_rounded,
                    title: 'Nenhum medicamento ainda',
                    message:
                        'Cadastre os medicamentos prescritos para receber lembretes.',
                    actionLabel: 'Cadastrar medicamento',
                    onAction: () => context.push('/medications/new'),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => i == 0
                      ? Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            Fmt.plural(
                              list.length,
                              'medicamento',
                              'medicamentos',
                            ),
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(color: AppColors.textMuted),
                          ),
                        )
                      : MedicationCard(overview: list[i - 1]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
