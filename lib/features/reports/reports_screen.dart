import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../domain/services/report_service.dart';
import '../../state/providers.dart';

/// Tela 17 — Relatórios e gráficos.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.initialMemberId});

  final int? initialMemberId;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _days = 7;
  late int? _memberId = widget.initialMemberId;

  @override
  void didUpdateWidget(covariant ReportsScreen old) {
    super.didUpdateWidget(old);
    if (widget.initialMemberId != old.initialMemberId)
      _memberId = widget.initialMemberId;
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(membersProvider).value ?? const [];
    final report = ref.watch(
      reportProvider((days: _days, memberId: _memberId)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Filtros em uma única linha acima dos gráficos.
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
                        'Toda a família',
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
            child: AsyncView<ReportData>(
              value: report,
              onRetry: () => ref.invalidate(reportProvider),
              builder: (r) => r.stats.total == 0 && r.stock.isEmpty
                  ? const EmptyState(
                      icon: Icons.insights_rounded,
                      title: 'Ainda sem dados',
                      message:
                          'Os gráficos aparecem quando houver doses programadas.',
                    )
                  : _ReportBody(r: r, showMembers: _memberId == null),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.r, required this.showMembers});

  final ReportData r;
  final bool showMembers;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final a = r.stats.adherence;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(
          '${Fmt.date(r.from)} a ${Fmt.date(r.to)}',
          style: t.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 8),
        _ChartCard(
          title: 'Adesão ao tratamento',
          subtitle: 'Doses tomadas entre as que já deveriam ter sido tomadas',
          child: Row(
            children: [
              SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 50,
                        startDegreeOffset: -90,
                        sections: (r.stats.taken + r.stats.missed) == 0
                            ? [
                                PieChartSectionData(
                                  value: 1,
                                  color: AppColors.chartGrid,
                                  radius: 20,
                                  showTitle: false,
                                ),
                              ]
                            : [
                                PieChartSectionData(
                                  value: r.stats.taken.toDouble(),
                                  color: AppColors.chartTaken,
                                  radius: 20,
                                  showTitle: false,
                                ),
                                PieChartSectionData(
                                  value: r.stats.missed.toDouble(),
                                  color: AppColors.chartMissed,
                                  radius: 20,
                                  showTitle: false,
                                ),
                              ],
                      ),
                    ),
                    Semantics(
                      label: a == null
                          ? 'Sem dados de adesão'
                          : 'Adesão ${Fmt.percent(a)}',
                      child: Text(
                        a == null ? '—' : Fmt.percent(a),
                        style: t.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _LegendValue(
                      color: AppColors.chartTaken,
                      label: 'Tomadas',
                      value: r.stats.taken,
                    ),
                    _LegendValue(
                      color: AppColors.chartMissed,
                      label: 'Esquecidas',
                      value: r.stats.missed,
                    ),
                    if (r.stats.pending > 0)
                      _LegendValue(
                        color: AppColors.chartGrid,
                        label: 'Pendentes',
                        value: r.stats.pending,
                      ),
                    const SizedBox(height: 6),
                    Text(
                      _adherenceMessage(a),
                      style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _ChartCard(
          title: 'Doses tomadas e esquecidas',
          subtitle: r.days.length > 31 ? 'Por semana' : 'Por dia',
          legend: const [
            (AppColors.chartTaken, 'Tomadas'),
            (AppColors.chartMissed, 'Esquecidas'),
          ],
          child: SizedBox(
            height: 220,
            child: _TakenMissedBars(buckets: _buckets(r)),
          ),
        ),
        const SizedBox(height: 14),
        _ChartCard(
          title: 'Evolução da adesão',
          subtitle: r.days.length > 31 ? '% por semana' : '% por dia',
          child: SizedBox(
            height: 200,
            child: _AdherenceLine(buckets: _buckets(r)),
          ),
        ),
        if (showMembers && r.byMember.length > 1) ...[
          const SizedBox(height: 14),
          _ChartCard(
            title: 'Adesão por membro',
            child: Column(
              children: [
                for (final m in r.byMember)
                  _HBar(
                    leading: MemberAvatar(m.member, size: 32),
                    label: m.member.firstName,
                    ratio: m.stats.adherence,
                    valueText: m.stats.adherence == null
                        ? '—'
                        : Fmt.percent(m.stats.adherence!),
                    color: AppColors.chartTaken,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        _ChartCard(
          title: 'Situação do estoque',
          subtitle: 'A linha escura marca o limite mínimo',
          child: Column(
            children: [
              if (r.stock.isEmpty) const Text('Nenhum medicamento.'),
              for (final o in r.stock)
                _StockBar(
                  label: '${o.medication.name} · ${o.member.firstName}',
                  qty: o.medication.stockQuantity,
                  min: o.medication.stockMinimum,
                  unit: o.medication.form.unitFor(o.medication.stockQuantity),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Visão em tabela (acessibilidade: os mesmos dados dos gráficos em texto).
        _ChartCard(
          title: 'Por medicamento',
          child: Column(
            children: [
              for (final m in r.byMedication)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m.medication.name} ${m.medication.dosage}',
                              style: t.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${m.member.firstName} · ${m.stats.taken} tomadas · '
                              '${m.stats.missed} esquecidas',
                              style: t.bodyMedium?.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        m.stats.adherence == null
                            ? '—'
                            : Fmt.percent(m.stats.adherence!),
                        style: t.titleLarge,
                      ),
                    ],
                  ),
                ),
              if (r.byMedication.isEmpty) const Text('Sem doses no período.'),
            ],
          ),
        ),
      ],
    );
  }

  static String _adherenceMessage(double? a) {
    if (a == null) return 'Ainda não há doses concluídas no período.';
    if (a >= 0.9) return 'Excelente! O tratamento está sendo seguido.';
    if (a >= 0.75) return 'Bom, mas algumas doses foram esquecidas.';
    return 'Muitas doses esquecidas. Revise os horários e lembretes.';
  }

  /// Agrupa por dia (até 31 dias) ou por semana.
  static List<_Bucket> _buckets(ReportData r) {
    if (r.days.length <= 31) {
      return [
        for (final d in r.days)
          _Bucket(
            r.days.length <= 7 ? Fmt.weekdayShort(d.day) : '${d.day.day}',
            Fmt.date(d.day),
            d.stats,
          ),
      ];
    }
    final out = <_Bucket>[];
    for (var i = 0; i < r.days.length; i += 7) {
      final chunk = r.days.sublist(i, math.min(i + 7, r.days.length));
      var taken = 0, missed = 0;
      for (final c in chunk) {
        taken += c.stats.taken;
        missed += c.stats.missed;
      }
      out.add(
        _Bucket(
          Fmt.shortDate(chunk.first.day),
          'Semana de ${Fmt.shortDate(chunk.first.day)} a ${Fmt.shortDate(chunk.last.day)}',
          DoseStats(taken: taken, missed: missed),
        ),
      );
    }
    return out;
  }
}

class _Bucket {
  const _Bucket(this.label, this.longLabel, this.stats);

  final String label;
  final String longLabel;
  final DoseStats stats;
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    this.subtitle,
    required this.child,
    this.legend,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<(Color, String)>? legend;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: t.titleLarge)),
          if (subtitle != null)
            Text(
              subtitle!,
              style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
          if (legend != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              children: [
                for (final (c, l) in legend!)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(l, style: t.bodyMedium),
                    ],
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _LegendValue extends StatelessWidget {
  const _LegendValue({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: t.bodyLarge)),
          Text(
            '$value',
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

const _axisStyle = TextStyle(
  fontSize: 13,
  color: AppColors.textMuted,
  fontWeight: FontWeight.w600,
);

class _TakenMissedBars extends StatelessWidget {
  const _TakenMissedBars({required this.buckets});

  final List<_Bucket> buckets;

  @override
  Widget build(BuildContext context) {
    final maxY = buckets.fold<int>(
      0,
      (m, b) => math.max(m, b.stats.taken + b.stats.missed),
    );
    final top = math.max(4, (maxY * 1.15).ceil()).toDouble();
    final width = buckets.length <= 7
        ? 22.0
        : (buckets.length <= 14 ? 12.0 : 7.0);
    final labelEvery = buckets.length <= 7 ? 1 : (buckets.length <= 14 ? 2 : 5);
    return BarChart(
      BarChartData(
        maxY: top,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: math.max(1, (top / 4).ceilToDouble()),
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.chartGrid, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: math.max(1, (top / 4).ceilToDouble()),
              getTitlesWidget: (v, meta) =>
                  Text(v.toInt().toString(), style: _axisStyle),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= buckets.length || i % labelEvery != 0)
                  return const SizedBox();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(buckets[i].label, style: _axisStyle),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItem: (group, gi, rod, ri) {
              final b = buckets[group.x];
              return BarTooltipItem(
                '${b.longLabel}\n',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                children: [
                  TextSpan(
                    text:
                        'Tomadas: ${b.stats.taken}\nEsquecidas: ${b.stats.missed}',
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ],
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: (buckets[i].stats.taken + buckets[i].stats.missed)
                      .toDouble(),
                  width: width,
                  color: Colors.transparent,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                  rodStackItems: [
                    BarChartRodStackItem(
                      0,
                      buckets[i].stats.taken.toDouble(),
                      AppColors.chartTaken,
                    ),
                    // Separador de 2px entre os segmentos (cor da superfície).
                    if (buckets[i].stats.taken > 0 &&
                        buckets[i].stats.missed > 0)
                      BarChartRodStackItem(
                        buckets[i].stats.taken.toDouble(),
                        buckets[i].stats.taken + 0.04 * top / 4,
                        Colors.white,
                      ),
                    BarChartRodStackItem(
                      buckets[i].stats.taken.toDouble() +
                          (buckets[i].stats.taken > 0 &&
                                  buckets[i].stats.missed > 0
                              ? 0.04 * top / 4
                              : 0),
                      (buckets[i].stats.taken + buckets[i].stats.missed)
                          .toDouble(),
                      AppColors.chartMissed,
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AdherenceLine extends StatelessWidget {
  const _AdherenceLine({required this.buckets});

  final List<_Bucket> buckets;

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[
      for (var i = 0; i < buckets.length; i++)
        buckets[i].stats.adherence == null
            ? FlSpot.nullSpot
            : FlSpot(i.toDouble(), buckets[i].stats.adherence! * 100),
    ];
    if (spots.every((s) => s == FlSpot.nullSpot)) {
      return const Center(child: Text('Sem doses concluídas no período.'));
    }
    final labelEvery = buckets.length <= 7 ? 1 : (buckets.length <= 14 ? 2 : 5);
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: 100,
        minX: 0,
        maxX: math.max(1, buckets.length - 1).toDouble(),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: 25,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.chartGrid, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: 25,
              getTitlesWidget: (v, meta) =>
                  Text('${v.toInt()}%', style: _axisStyle),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (v != i.toDouble() ||
                    i < 0 ||
                    i >= buckets.length ||
                    i % labelEvery != 0) {
                  return const SizedBox();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(buckets[i].label, style: _axisStyle),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            fitInsideHorizontally: true,
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  '${buckets[s.x.toInt()].longLabel}\n${s.y.round()}% de adesão',
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            color: AppColors.chartTaken,
            barWidth: 2,
            isCurved: false,
            dotData: FlDotData(
              getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                radius: 4,
                color: AppColors.chartTaken,
                strokeWidth: 2,
                strokeColor: Colors.white,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              color: AppColors.chartTaken.withValues(alpha: 0.08),
            ),
          ),
        ],
      ),
    );
  }
}

class _HBar extends StatelessWidget {
  const _HBar({
    required this.leading,
    required this.label,
    required this.ratio,
    required this.valueText,
    required this.color,
  });

  final Widget leading;
  final String label;
  final double? ratio;
  final String valueText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: t.bodyLarge,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio ?? 0,
                minHeight: 12,
                color: color,
                backgroundColor: AppColors.chartGrid,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 48,
            child: Text(
              valueText,
              textAlign: TextAlign.end,
              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _StockBar extends StatelessWidget {
  const _StockBar({
    required this.label,
    required this.qty,
    required this.min,
    required this.unit,
  });

  final String label;
  final double qty;
  final double min;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final low = qty <= min;
    final scale = [qty, min * 3, 1.0].reduce(math.max);
    return Semantics(
      label:
          '$label: ${Fmt.qty(qty)} $unit, mínimo ${Fmt.qty(min)}${low ? ', estoque baixo' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (low) ...[
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.danger,
                    size: 20,
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${Fmt.qty(qty)} $unit',
                  style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                return SizedBox(
                  height: 18,
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 4,
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppColors.chartGrid,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 4,
                        child: Container(
                          width: (qty / scale).clamp(0, 1) * w,
                          height: 10,
                          decoration: BoxDecoration(
                            color: low
                                ? AppColors.chartMissed
                                : AppColors.chartTaken,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      if (min > 0)
                        Positioned(
                          left: ((min / scale).clamp(0, 1) * w - 1).clamp(
                            0,
                            w - 2,
                          ),
                          top: 0,
                          child: Container(
                            width: 2,
                            height: 18,
                            color: AppColors.text,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
