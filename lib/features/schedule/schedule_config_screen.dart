import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/common.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';
import 'schedule_editor.dart';

/// Tela 12 — Configuração de horários (frequência, horários, início e término).
class ScheduleConfigScreen extends ConsumerStatefulWidget {
  const ScheduleConfigScreen({super.key, required this.medicationId});
  final int medicationId;

  @override
  ConsumerState<ScheduleConfigScreen> createState() => _ScheduleConfigScreenState();
}

class _ScheduleConfigScreenState extends ConsumerState<ScheduleConfigScreen> {
  final _form = GlobalKey<FormState>();
  ScheduleDraft? _draft;
  int? _scheduleId;
  String _medName = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    ref
        .read(medicationServiceProvider)
        .detail(ref.read(groupIdProvider), widget.medicationId)
        .then((d) {
      if (!mounted) return;
      setState(() {
        _medName = '${d.medication.name} ${d.medication.dosage}';
        _draft = d.schedule == null ? ScheduleDraft() : ScheduleDraft.from(d.schedule!);
        _scheduleId = d.schedule?.id;
      });
    }, onError: (Object e) {
      if (mounted) showError(context, e);
    });
  }

  Future<void> _save() async {
    final d = _draft!;
    if (!_form.currentState!.validate()) return;
    final e = d.validate();
    if (e != null) {
      showError(context, e);
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(appActionsProvider).updateSchedule(
          widget.medicationId, d.toSchedule(id: _scheduleId, medicationId: widget.medicationId));
      if (mounted) {
        showSuccess(context, 'Horários salvos. Os lembretes foram reprogramados.');
        context.pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = _draft;
    return Scaffold(
      appBar: AppBar(title: const Text('Horários')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                children: [
                  Text(_medName, style: t.headlineSmall),
                  const SizedBox(height: 20),
                  Text('Período do tratamento', style: t.titleMedium),
                  const SizedBox(height: 10),
                  TreatmentDurationEditor(draft: d, onChanged: () => setState(() {})),
                  const SizedBox(height: 24),
                  ScheduleEditor(draft: d, onChanged: () => setState(() {})),
                  const SizedBox(height: 20),
                  SchedulePreview(draft: d),
                  const SizedBox(height: 12),
                  const InfoBanner(
                    message: 'O histórico já registrado não é alterado. '
                        'O novo cronograma vale a partir de agora.',
                  ),
                  const SizedBox(height: 24),
                  LoadingButton(
                      label: 'Salvar horários',
                      icon: Icons.check_rounded,
                      onPressed: _save,
                      loading: _loading),
                ],
              ),
            ),
    );
  }
}
