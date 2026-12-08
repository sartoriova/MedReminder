import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/dose_schedule.dart';
import '../../domain/services/schedule_generator.dart';
import '../../domain/services/validators.dart';

/// Rascunho editável de uma programação de doses.
class ScheduleDraft {
  ScheduleDraft({
    this.type = FrequencyType.fixedTimes,
    List<int>? times,
    this.intervalHours = 8,
    Set<int>? weekdays,
    DateTime? startDate,
    this.continuous = false,
    this.durationText = '',
  })  : times = times ?? [8 * 60],
        weekdays = weekdays ?? {1, 2, 3, 4, 5},
        startDate = startDate ?? dateOnly(DateTime.now());

  factory ScheduleDraft.from(DoseSchedule s) => ScheduleDraft(
        type: s.type,
        times: List.of(s.timesMinutes),
        intervalHours: s.intervalHours ?? 8,
        weekdays: s.weekdays.isEmpty ? null : Set.of(s.weekdays),
        startDate: s.startDate,
        continuous: s.isContinuous,
        durationText: s.durationDays?.toString() ?? '',
      );

  FrequencyType type;
  List<int> times;
  int intervalHours;
  Set<int> weekdays;
  DateTime startDate;
  bool continuous;
  String durationText;

  int? get durationDays => continuous ? null : int.tryParse(durationText.trim());

  /// Mensagem de erro (ou null se válido).
  String? validate() {
    if (!continuous) {
      final e = Validators.durationDays(durationText);
      if (e != null) return e;
    }
    if (times.isEmpty) return 'Adicione pelo menos um horário.';
    if (type == FrequencyType.weekdays && weekdays.isEmpty) {
      return 'Escolha pelo menos um dia da semana.';
    }
    return null;
  }

  DoseSchedule toSchedule({int? id, int? medicationId}) => DoseSchedule(
        id: id,
        medicationId: medicationId,
        type: type,
        timesMinutes: type == FrequencyType.interval ? [times.first] : (List.of(times)..sort()),
        intervalHours: type == FrequencyType.interval ? intervalHours : null,
        weekdays: type == FrequencyType.weekdays ? weekdays : const {},
        startDate: startDate,
        durationDays: durationDays,
      );
}

/// Seção de "Duração do tratamento" (início + dias ou uso contínuo).
class TreatmentDurationEditor extends StatefulWidget {
  const TreatmentDurationEditor({super.key, required this.draft, required this.onChanged});

  final ScheduleDraft draft;
  final VoidCallback onChanged;

  @override
  State<TreatmentDurationEditor> createState() => _TreatmentDurationEditorState();
}

class _TreatmentDurationEditorState extends State<TreatmentDurationEditor> {
  late final _duration = TextEditingController(text: widget.draft.durationText);

  @override
  void dispose() {
    _duration.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: widget.draft.startDate,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
      helpText: 'Início do tratamento',
    );
    if (d != null) {
      widget.draft.startDate = d;
      widget.onChanged();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final t = Theme.of(context).textTheme;
    final end = d.toSchedule().endDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _pickStart,
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Data de início *',
              prefixIcon: Icon(Icons.event_rounded),
              suffixIcon: Icon(Icons.calendar_month_rounded),
            ),
            child: Text(Fmt.date(d.startDate), style: t.bodyLarge),
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Por X dias'), icon: Icon(Icons.timelapse_rounded)),
            ButtonSegment(value: true, label: Text('Uso contínuo'), icon: Icon(Icons.all_inclusive_rounded)),
          ],
          selected: {d.continuous},
          onSelectionChanged: (s) {
            d.continuous = s.first;
            widget.onChanged();
            setState(() {});
          },
        ),
        const SizedBox(height: 16),
        if (!d.continuous)
          TextFormField(
            controller: _duration,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Duração do tratamento (dias) *',
              prefixIcon: const Icon(Icons.date_range_rounded),
              helperText: end == null ? null : 'Término em ${Fmt.date(end)}',
            ),
            validator: (_) => d.continuous ? null : Validators.durationDays(d.durationText),
            onChanged: (v) {
              d.durationText = v;
              widget.onChanged();
              setState(() {});
            },
          )
        else
          const InfoBanner(
            message: 'Sem data de término. Os lembretes continuam até você alterar ou '
                'excluir o medicamento.',
          ),
      ],
    );
  }
}

/// Editor de frequência e horários das doses.
class ScheduleEditor extends StatefulWidget {
  const ScheduleEditor({super.key, required this.draft, required this.onChanged});

  final ScheduleDraft draft;
  final VoidCallback onChanged;

  @override
  State<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<ScheduleEditor> {
  ScheduleDraft get d => widget.draft;

  void _changed() {
    widget.onChanged();
    setState(() {});
  }

  Future<int?> _pickTime(int? initial) async {
    final init = initial ?? 8 * 60;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: init ~/ 60, minute: init % 60),
      helpText: 'Horário da dose',
      initialEntryMode: TimePickerEntryMode.dial,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  Future<void> _addTime() async {
    final suggestion = d.times.isEmpty ? 8 * 60 : (d.times.last + 6 * 60) % (24 * 60);
    final m = await _pickTime(suggestion);
    if (m == null) return;
    if (d.times.contains(m)) {
      if (mounted) showError(context, 'O horário ${formatMinutes(m)} já foi adicionado.');
      return;
    }
    d.times = [...d.times, m]..sort();
    _changed();
  }

  Future<void> _editTime(int index) async {
    final m = await _pickTime(d.times[index]);
    if (m == null) return;
    final others = [...d.times]..removeAt(index);
    if (others.contains(m)) {
      if (mounted) showError(context, 'O horário ${formatMinutes(m)} já foi adicionado.');
      return;
    }
    d.times = [...others, m]..sort();
    _changed();
  }

  /// Preenche horários comuns (1x, 2x, 3x, 4x ao dia).
  void _preset(int perDay) {
    d.times = switch (perDay) {
      1 => [8 * 60],
      2 => [8 * 60, 20 * 60],
      3 => [8 * 60, 14 * 60, 20 * 60],
      _ => [6 * 60, 12 * 60, 18 * 60, 24 * 60 - 60],
    };
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Com que frequência?', style: t.titleMedium),
        const SizedBox(height: 10),
        for (final f in FrequencyType.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _FrequencyOption(
              type: f,
              selected: d.type == f,
              onTap: () {
                d.type = f;
                if (f == FrequencyType.interval && d.times.isEmpty) d.times = [8 * 60];
                _changed();
              },
            ),
          ),
        const SizedBox(height: 12),
        if (d.type == FrequencyType.weekdays) ...[
          Text('Em quais dias?', style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, name) in const [
                (1, 'Seg'), (2, 'Ter'), (3, 'Qua'), (4, 'Qui'), (5, 'Sex'), (6, 'Sáb'), (7, 'Dom')
              ])
                FilterChip(
                  label: Text(name),
                  selected: d.weekdays.contains(i),
                  onSelected: (s) {
                    s ? d.weekdays.add(i) : d.weekdays.remove(i);
                    _changed();
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (d.type == FrequencyType.interval) ...[
          Text('Intervalo entre as doses', style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in const [4, 6, 8, 12, 24, 48])
                ChoiceChip(
                  label: Text('$h em $h h'),
                  selected: d.intervalHours == h,
                  onSelected: (_) {
                    d.intervalHours = h;
                    _changed();
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Horário da primeira dose', style: t.titleMedium),
          const SizedBox(height: 10),
          _TimeTile(
            minutes: d.times.isEmpty ? 8 * 60 : d.times.first,
            onTap: () async {
              final m = await _pickTime(d.times.isEmpty ? null : d.times.first);
              if (m != null) {
                d.times = [m];
                _changed();
              }
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Horários do dia: ${_intervalPreview()}',
            style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(child: Text('Horários das doses', style: t.titleMedium)),
              PopupMenuButton<int>(
                tooltip: 'Sugestões de horários',
                onSelected: _preset,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 1, child: Text('1x ao dia (08:00)')),
                  PopupMenuItem(value: 2, child: Text('2x ao dia (08:00 e 20:00)')),
                  PopupMenuItem(value: 3, child: Text('3x ao dia (08:00, 14:00, 20:00)')),
                  PopupMenuItem(value: 4, child: Text('4x ao dia (6 em 6 horas)')),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 20),
                    SizedBox(width: 4),
                    Text('Sugestões',
                        style: TextStyle(
                            color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 16)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < d.times.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _TimeTile(
                minutes: d.times[i],
                onTap: () => _editTime(i),
                onRemove: d.times.length > 1
                    ? () {
                        d.times = [...d.times]..removeAt(i);
                        _changed();
                      }
                    : null,
              ),
            ),
          OutlinedButton.icon(
            onPressed: d.times.length >= 12 ? null : _addTime,
            icon: const Icon(Icons.add_alarm_rounded),
            label: const Text('Adicionar horário'),
          ),
        ],
      ],
    );
  }

  /// Horários do dia resultantes do intervalo (ex.: 08:00, 16:00, 00:00).
  String _intervalPreview() {
    if (d.times.isEmpty) return '-';
    final h = d.intervalHours.clamp(1, 72);
    if (h >= 24) return '${formatMinutes(d.times.first)} (a cada ${h ~/ 24} dia(s))';
    final perDay = (24 / h).ceil();
    return [for (var k = 0; k < perDay; k++) formatMinutes((d.times.first + k * h * 60) % 1440)]
        .join(', ');
  }
}

class _FrequencyOption extends StatelessWidget {
  const _FrequencyOption({required this.type, required this.selected, required this.onTap});

  final FrequencyType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, desc) = switch (type) {
      FrequencyType.fixedTimes => (Icons.today_rounded, 'Ex.: 08:00, 14:00 e 20:00'),
      FrequencyType.interval => (Icons.update_rounded, 'Ex.: de 8 em 8 horas'),
      FrequencyType.weekdays => (Icons.date_range_rounded, 'Ex.: segunda, quarta e sexta'),
    };
    return Semantics(
      selected: selected,
      button: true,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        color: selected ? AppColors.primarySoft : null,
        borderColor: selected ? AppColors.primary : null,
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(type.label,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(desc, style: const TextStyle(fontSize: 15, color: AppColors.textMuted)),
                ],
              ),
            ),
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? AppColors.primary : AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({required this.minutes, required this.onTap, this.onRemove});

  final int minutes;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          const Icon(Icons.alarm_rounded, color: AppColors.primary, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Text(formatMinutes(minutes),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          const Text('Alterar',
              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 16)),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remover horário',
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, color: AppColors.danger),
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// Resumo do cronograma gerado (quantas doses, de quando até quando).
class SchedulePreview extends StatelessWidget {
  const SchedulePreview({super.key, required this.draft});
  final ScheduleDraft draft;

  @override
  Widget build(BuildContext context) {
    if (draft.validate() != null) return const SizedBox.shrink();
    final s = draft.toSchedule();
    final total = const ScheduleGenerator().totalDoses(s);
    final end = s.endDate;
    final msg = end == null
        ? '${s.summary}. Uso contínuo a partir de ${Fmt.date(s.startDate)}.'
        : '${s.summary}. Serão ${Fmt.plural(total ?? 0, 'dose', 'doses')} de '
            '${Fmt.date(s.startDate)} a ${Fmt.date(end)}.';
    return InfoBanner(
      icon: Icons.event_available_rounded,
      color: AppColors.primary,
      background: AppColors.primarySoft,
      title: 'Cronograma',
      message: msg,
    );
  }
}
