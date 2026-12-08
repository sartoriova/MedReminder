import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_occurrence.dart';
import '../../domain/services/report_service.dart';
import '../../state/providers.dart';
import '../doses/dose_ui.dart';

/// Tela 13 — Cronograma diário de medicamentos.
class DailyScheduleScreen extends ConsumerStatefulWidget {
  const DailyScheduleScreen({super.key});

  @override
  ConsumerState<DailyScheduleScreen> createState() =>
      _DailyScheduleScreenState();
}

class _DailyScheduleScreenState extends ConsumerState<DailyScheduleScreen> {
  DateTime _day = dateOnly(DateTime.now());
  int? _memberId;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
    );
    if (d != null) setState(() => _day = d);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final members = ref.watch(membersProvider).value ?? const [];
    final doses = ref.watch(
      dayScheduleProvider((day: _day, memberId: _memberId)),
    );
    final today = dateOnly(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cronograma do dia'),
        actions: [
          IconButton(
            tooltip: 'Escolher data',
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: _pickDate,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 92,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: 14,
              itemBuilder: (context, i) {
                final d = addDays(today, i - 3);
                final sel = isSameDay(d, _day);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Semantics(
                    selected: sel,
                    button: true,
                    label: Fmt.weekdayLong(d),
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => _day = d),
                      child: Container(
                        width: 62,
                        decoration: BoxDecoration(
                          color: sel ? AppColors.primary : Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isSameDay(d, today)
                                ? AppColors.primary
                                : AppColors.border,
                            width: isSameDay(d, today) ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              Fmt.weekdayShort(d),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: sel ? Colors.white : AppColors.textMuted,
                              ),
                            ),
                            Text(
                              '${d.day}',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: sel ? Colors.white : AppColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (members.length > 1)
            SizedBox(
              height: 60,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(Fmt.relativeDay(_day), style: t.titleLarge),
                ),
                if (doses.hasValue && doses.requireValue.isNotEmpty)
                  Text(
                    _summary(DoseStats.from(doses.requireValue)),
                    style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AsyncView<List<DoseOccurrence>>(
              value: doses,
              onRetry: () => ref.invalidate(dayScheduleProvider),
              builder: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.event_available_rounded,
                    title: 'Nenhuma dose neste dia',
                    message: 'Não há medicamentos programados para esta data.',
                  );
                }
                final groups = <String, List<DoseOccurrence>>{};
                for (final o in list) {
                  groups.putIfAbsent(_period(o.scheduledAt), () => []).add(o);
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    for (final e in groups.entries) ...[
                      SectionHeader(
                        e.key,
                        padding: const EdgeInsets.fromLTRB(4, 16, 0, 8),
                      ),
                      for (final o in e.value)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: DoseTile(
                            occurrence: o,
                            onTap: () => context.push(doseRoute(o)),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static String _summary(DoseStats s) => '${s.taken} de ${s.total} tomadas';

  static String _period(DateTime d) {
    final h = d.hour;
    if (h < 6) return 'Madrugada';
    if (h < 12) return 'Manhã';
    if (h < 18) return 'Tarde';
    return 'Noite';
  }
}
