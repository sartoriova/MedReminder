import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_avatar.dart';
import '../../data/models/dose_schedule.dart';
import '../../data/models/medication.dart';
import '../../data/models/member.dart';
import '../../domain/services/validators.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';
import '../schedule/schedule_editor.dart';

/// Telas 9 e 11 — Cadastro e edição de medicamento, em 3 passos simples:
/// 1) dados do medicamento, 2) tratamento e horários, 3) estoque.
class MedicationFormScreen extends ConsumerStatefulWidget {
  const MedicationFormScreen({super.key, this.medicationId, this.initialMemberId});

  final int? medicationId;
  final int? initialMemberId;

  @override
  ConsumerState<MedicationFormScreen> createState() => _MedicationFormScreenState();
}

class _MedicationFormScreenState extends ConsumerState<MedicationFormScreen> {
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>(), GlobalKey<FormState>()];
  final _name = TextEditingController();
  final _dosage = TextEditingController();
  final _formDesc = TextEditingController();
  final _instructions = TextEditingController();
  final _stock = TextEditingController();
  final _minimum = TextEditingController();
  final _doseAmount = TextEditingController(text: '1');

  AdministrationForm _form = AdministrationForm.comprimido;
  int? _memberId;
  ScheduleDraft _schedule = ScheduleDraft();
  Medication? _original;
  int? _scheduleId;
  int _step = 0;
  bool _loading = false;
  bool _loaded = false;

  bool get _editing => widget.medicationId != null;

  static const _titles = ['Medicamento', 'Tratamento e horários', 'Estoque'];

  @override
  void initState() {
    super.initState();
    _memberId = widget.initialMemberId;
    if (_editing) {
      ref
          .read(medicationServiceProvider)
          .detail(ref.read(groupIdProvider), widget.medicationId!)
          .then((d) {
        if (!mounted) return;
        final m = d.medication;
        setState(() {
          _original = m;
          _name.text = m.name;
          _dosage.text = m.dosage;
          _form = m.form;
          _formDesc.text = m.formDescription ?? '';
          _instructions.text = m.instructions ?? '';
          _stock.text = Fmt.qty(m.stockQuantity);
          _minimum.text = Fmt.qty(m.stockMinimum);
          _doseAmount.text = Fmt.qty(m.doseAmount);
          _memberId = m.memberId;
          if (d.schedule != null) {
            _schedule = ScheduleDraft.from(d.schedule!);
            _scheduleId = d.schedule!.id;
          }
          _loaded = true;
        });
      }, onError: (Object e) {
        if (mounted) showError(context, e);
      });
    } else {
      _loaded = true;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _dosage, _formDesc, _instructions, _stock, _minimum, _doseAmount]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _validateStep(int step) {
    final ok = _forms[step].currentState?.validate() ?? true;
    if (!ok) return false;
    if (step == 0 && _memberId == null) {
      showError(context, 'Escolha quem vai usar o medicamento.');
      return false;
    }
    if (step == 1) {
      final e = _schedule.validate();
      if (e != null) {
        showError(context, e);
        return false;
      }
    }
    return true;
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (!_validateStep(_step)) return;
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _save();
    }
  }

  void _back() {
    FocusScope.of(context).unfocus();
    if (_step == 0) {
      context.pop();
    } else {
      setState(() => _step--);
    }
  }

  Future<void> _save() async {
    setState(() => _loading = true);
    final groupId = ref.read(groupIdProvider);
    final med = Medication(
      id: _original?.id,
      groupId: groupId,
      memberId: _memberId!,
      name: _name.text,
      dosage: _dosage.text,
      form: _form,
      formDescription: _form == AdministrationForm.outro ? _formDesc.text : null,
      instructions: _instructions.text,
      stockQuantity: Validators.parseNumber(_stock.text) ?? 0,
      stockMinimum: Validators.parseNumber(_minimum.text) ?? 0,
      doseAmount: Validators.parseNumber(_doseAmount.text) ?? 1,
      active: _original?.active ?? true,
      createdAt: _original?.createdAt,
    );
    final schedule = _schedule.toSchedule(id: _scheduleId, medicationId: _original?.id);
    final actions = ref.read(appActionsProvider);
    try {
      if (_editing) {
        await actions.updateMedication(med, schedule);
        if (mounted) {
          showSuccess(context, '${med.name} atualizado.');
          context.pop();
        }
      } else {
        final saved = await actions.createMedication(med, schedule);
        if (mounted) {
          showSuccess(context, '${saved.name} cadastrado. Os lembretes já estão programados.');
          context.pushReplacement('/medications/${saved.id}');
        }
      }
    } on ValidationException catch (e) {
      if (!mounted) return;
      // Volta ao passo com o problema.
      final f = e.fieldErrors.keys.toSet();
      final step = f.intersection({'name', 'dosage', 'formDescription', 'member'}).isNotEmpty
          ? 0
          : f.intersection({'times', 'interval', 'weekdays', 'duration'}).isNotEmpty
              ? 1
              : _step;
      setState(() => _step = step);
      showError(context, e);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_editing ? 'Editar medicamento' : 'Novo medicamento'),
          leading: IconButton(
            tooltip: _step == 0 ? 'Fechar' : 'Voltar',
            icon: Icon(_step == 0 ? Icons.close_rounded : Icons.arrow_back_rounded),
            onPressed: _back,
          ),
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Passo ${_step + 1} de 3 · ${_titles[_step]}',
                            style: t.titleMedium?.copyWith(color: AppColors.primaryDark)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (var i = 0; i < 3; i++)
                              Expanded(
                                child: Container(
                                  height: 6,
                                  margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                                  decoration: BoxDecoration(
                                    color: i <= _step ? AppColors.primary : AppColors.border,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _step,
                      children: [_stepData(), _stepSchedule(), _stepStock()],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: Row(
                        children: [
                          if (_step > 0) ...[
                            Expanded(
                              child: OutlinedButton(
                                  onPressed: _loading ? null : _back, child: const Text('Voltar')),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            flex: 2,
                            child: LoadingButton(
                              label: _step < 2
                                  ? 'Continuar'
                                  : (_editing ? 'Salvar alterações' : 'Salvar medicamento'),
                              icon: _step < 2 ? Icons.arrow_forward_rounded : Icons.check_rounded,
                              loading: _loading,
                              onPressed: _next,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _stepData() {
    final t = Theme.of(context).textTheme;
    final members = ref.watch(membersProvider);
    return Form(
      key: _forms[0],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text('Para quem é? *', style: t.titleMedium),
          const SizedBox(height: 10),
          members.when(
            data: (list) => list.isEmpty
                ? InfoBanner.warning(
                    message: 'Cadastre primeiro um membro do grupo.',
                    action: TextButton(
                      onPressed: () async {
                        final id = await context.push<int>('/members/new');
                        if (id != null) setState(() => _memberId = id);
                      },
                      child: const Text('Adicionar membro'),
                    ),
                  )
                : _MemberPicker(
                    members: list,
                    selected: _memberId,
                    onSelected: (id) => setState(() => _memberId = id),
                  ),
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text(friendlyError(e)),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nome do medicamento *',
              hintText: 'Ex.: Paracetamol',
              prefixIcon: Icon(Icons.medication_rounded),
            ),
            validator: (v) => Validators.required(v, 'Informe o nome do medicamento.'),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _dosage,
            decoration: const InputDecoration(
              labelText: 'Dosagem *',
              hintText: 'Ex.: 500 mg',
              helperText: 'Como está na receita ou na embalagem.',
              prefixIcon: Icon(Icons.scale_rounded),
            ),
            validator: (v) => Validators.required(v, 'Informe a dosagem (ex.: 500 mg).'),
          ),
          const SizedBox(height: 20),
          Text('Forma de administração *', style: t.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in AdministrationForm.values)
                ChoiceChip(
                  avatar: Icon(AppColors.formIcon(f), size: 20, color: AppColors.primary),
                  label: Text(f.label, style: TextStyle(color: Colors.black),),
                  selected: _form == f,
                  onSelected: (_) => setState(() => _form = f),
                ),
            ],
          ),
          if (_form == AdministrationForm.outro) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: _formDesc,
              decoration: const InputDecoration(
                labelText: 'Qual forma? *',
                hintText: 'Ex.: Adesivo',
              ),
              validator: (v) => _form == AdministrationForm.outro
                  ? Validators.required(v, 'Descreva a forma de administração.')
                  : null,
            ),
          ],
          const SizedBox(height: 20),
          TextFormField(
            controller: _instructions,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Observações da receita (opcional)',
              hintText: 'Ex.: tomar após o café da manhã',
              prefixIcon: Icon(Icons.sticky_note_2_rounded),
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepSchedule() {
    final t = Theme.of(context).textTheme;
    return Form(
      key: _forms[1],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text('Duração do tratamento *', style: t.titleMedium),
          const SizedBox(height: 10),
          TreatmentDurationEditor(draft: _schedule, onChanged: () => setState(() {})),
          const SizedBox(height: 24),
          ScheduleEditor(draft: _schedule, onChanged: () => setState(() {})),
          const SizedBox(height: 20),
          SchedulePreview(draft: _schedule),
          if (_editing) ...[
            const SizedBox(height: 12),
            const InfoBanner(
              message: 'Alterar horários não muda o histórico já registrado. '
                  'O novo cronograma vale a partir de agora.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _stepStock() {
    final unit = _form.unitPlural;
    return Form(
      key: _forms[2],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          TextFormField(
            controller: _stock,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Quantidade disponível *',
              suffixText: unit,
              helperText: 'Quanto você tem agora em casa.',
              prefixIcon: const Icon(Icons.inventory_2_rounded),
            ),
            validator: (v) => Validators.nonNegativeNumber(v, 'Informe a quantidade em estoque.'),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _doseAmount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Quantidade por dose *',
              suffixText: unit,
              helperText: 'Quanto é usado em cada dose (descontado ao confirmar).',
              prefixIcon: const Icon(Icons.exposure_neg_1_rounded),
            ),
            validator: (v) => Validators.positiveNumber(v, 'Informe quanto é usado por dose.'),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _minimum,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Avisar quando restar (limite mínimo)',
              suffixText: unit,
              helperText: 'Você será avisado para repor quando o estoque chegar a este valor.',
              prefixIcon: const Icon(Icons.notification_important_rounded),
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? null
                : Validators.nonNegativeNumber(v, ''),
          ),
          const SizedBox(height: 20),
          Builder(builder: (context) {
            final stock = Validators.parseNumber(_stock.text);
            final per = Validators.parseNumber(_doseAmount.text);
            final perDay = _schedule.type == FrequencyType.interval
                ? 24 / _schedule.intervalHours
                : _schedule.times.length.toDouble();
            if (stock == null || per == null || per <= 0 || perDay <= 0) {
              return const SizedBox.shrink();
            }
            final days = (stock / per / perDay).floor();
            return InfoBanner(
              icon: Icons.calculate_rounded,
              message: 'Com esse estoque, dá para aproximadamente '
                  '${Fmt.plural(days, 'dia', 'dias')} de tratamento.',
            );
          }),
        ],
      ),
    );
  }
}

class _MemberPicker extends StatelessWidget {
  const _MemberPicker({required this.members, required this.selected, required this.onSelected});

  final List<Member> members;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final m in members)
          ChoiceChip(
            avatar: MemberAvatar(m, size: 28),
            label: Text(m.name, style: TextStyle(color: Colors.black),),
            selected: selected == m.id,
            onSelected: (_) => onSelected(m.id!),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          ),
      ],
    );
  }
}
