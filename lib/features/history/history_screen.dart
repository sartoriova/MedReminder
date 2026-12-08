import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_log.dart';
import '../../data/models/dose_occurrence.dart';
import '../../domain/services/report_service.dart';
import '../../state/providers.dart';
import '../doses/dose_ui.dart';

/// Tela 15 — Histórico de administrações.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key, this.medicationId});

  final int? medicationId;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  int _days = 7;
  int? _memberId;
  DoseStatus? _status;
  late int? _medicationId = widget.medicationId;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // A chave do provider precisa ser estável entre reconstruções: usa só a
    // data (o provider já limita a consulta ao momento atual).
    final today = dateOnly(DateTime.now());
    final members = ref.watch(membersProvider).value ?? const [];
    final filter = (
      from: addDays(today, -(_days - 1)),
      to: today,
      memberId: _memberId,
      medicationId: _medicationId,
      status: _status,
    );
    final history = ref.watch(historyProvider(filter));
    String? medName;
    if (_medicationId != null) {
      medName = ref
          .watch(medicationDetailProvider(_medicationId!))
          .value
          ?.medication
          .name;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Histórico')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 7, label: Text('7 dias')),
                ButtonSegment(value: 30, label: Text('30 dias')),
                ButtonSegment(value: 90, label: Text('90 dias')),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
          ),
          SizedBox(
            height: 60,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              children: [
                if (_medicationId != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text(medName ?? 'Medicamento'),
                      onDeleted: () => setState(() => _medicationId = null),
                      deleteButtonTooltipMessage: 'Remover filtro',
                    ),
                  ),
                for (final s in [null, ...DoseStatus.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        s == null ? 'Todas' : '${s.label}s',
                        style: TextStyle(color: Colors.black),
                      ),
                      selected: _status == s,
                      onSelected: (_) => setState(() => _status = s),
                    ),
                  ),
              ],
            ),
          ),
          if (members.length > 1 && _medicationId == null)
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text(
                        'Todos os membros',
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
            child: AsyncView<List<DoseOccurrence>>(
              value: history,
              onRetry: () => ref.invalidate(historyProvider),
              builder: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.history_rounded,
                    title: 'Nada no histórico',
                    message: 'As doses registradas no período aparecerão aqui.',
                  );
                }
                final stats = DoseStats.from(list);
                final byDay = <DateTime, List<DoseOccurrence>>{};
                for (final o in list) {
                  byDay.putIfAbsent(dateOnly(o.scheduledAt), () => []).add(o);
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 8,
                      ),
                      child: Row(
                        children: [
                          _Num('Tomadas', stats.taken, AppColors.success),
                          _Num('Esquecidas', stats.missed, AppColors.danger),
                          _Num('Pendentes', stats.pending, AppColors.warning),
                          _Num(
                            'Adesão',
                            null,
                            AppColors.primary,
                            text: stats.adherence == null
                                ? '—'
                                : Fmt.percent(stats.adherence!),
                          ),
                        ],
                      ),
                    ),
                    for (final e in byDay.entries) ...[
                      SectionHeader(
                        Fmt.relativeDay(e.key),
                        padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
                      ),
                      for (final o in e.value)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: DoseTile(
                            occurrence: o,
                            showQuickTake: false,
                            onTap: () => context.push(doseRoute(o)),
                          ),
                        ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'Toque em uma dose para corrigir o registro.',
                      style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.label, this.value, this.color, {this.text});

  final String label;
  final int? value;
  final Color color;
  final String? text;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            text ?? '$value',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          FittedBox(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
