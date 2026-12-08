import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/medication.dart';
import '../../domain/services/validators.dart';
import '../../state/app_actions.dart';

enum _Mode { restock, set, minimum }

/// Folha inferior para atualizar o estoque: repor, corrigir ou mudar o mínimo.
Future<void> showStockSheet(BuildContext context, Medication med) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _StockSheet(med: med),
    );

class _StockSheet extends ConsumerStatefulWidget {
  const _StockSheet({required this.med});
  final Medication med;

  @override
  ConsumerState<_StockSheet> createState() => _StockSheetState();
}

class _StockSheetState extends ConsumerState<_StockSheet> {
  final _form = GlobalKey<FormState>();
  final _value = TextEditingController();
  final _note = TextEditingController();
  _Mode _mode = _Mode.restock;
  bool _loading = false;

  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final v = Validators.parseNumber(_value.text)!;
    final a = ref.read(appActionsProvider);
    final m = widget.med;
    try {
      switch (_mode) {
        case _Mode.restock:
          final r = await a.restock(m.id!, v, note: _note.text);
          if (mounted) {
            showSuccess(context,
                'Estoque atualizado: ${Fmt.qty(r.medication.stockQuantity)} ${m.form.unitPlural}.');
          }
        case _Mode.set:
          final r = await a.setStock(m.id!, v, note: _note.text);
          if (mounted) {
            showSuccess(context,
                'Estoque corrigido para ${Fmt.qty(r.medication.stockQuantity)} ${m.form.unitPlural}.');
          }
        case _Mode.minimum:
          await a.setStockMinimum(m.id!, v);
          if (mounted) showSuccess(context, 'Limite mínimo atualizado.');
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = widget.med;
    final unit = m.form.unitPlural;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text('Estoque de ${m.name}', style: t.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Agora: ${Fmt.qty(m.stockQuantity)} ${m.form.unitFor(m.stockQuantity)} · '
              'mínimo ${Fmt.qty(m.stockMinimum)}',
              style: t.bodyLarge?.copyWith(
                  color: m.isLowStock ? AppColors.danger : AppColors.textMuted,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            SegmentedButton<_Mode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Mode.restock, label: Text('Repor')),
                ButtonSegment(value: _Mode.set, label: Text('Corrigir')),
                ButtonSegment(value: _Mode.minimum, label: Text('Mínimo')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() {
                _mode = s.first;
                _value.text = _mode == _Mode.minimum ? Fmt.qty(m.stockMinimum) : '';
              }),
            ),
            const SizedBox(height: 16),
            Text(
              switch (_mode) {
                _Mode.restock => 'Quanto você comprou? Será somado ao estoque atual.',
                _Mode.set => 'Conte quanto há em casa e informe o total exato.',
                _Mode.minimum => 'Avisaremos para repor quando o estoque chegar a este valor.',
              },
              style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: switch (_mode) {
                  _Mode.restock => 'Quantidade comprada',
                  _Mode.set => 'Quantidade atual',
                  _Mode.minimum => 'Limite mínimo',
                },
                suffixText: unit,
              ),
              validator: (v) => _mode == _Mode.restock
                  ? Validators.positiveNumber(v, 'Informe a quantidade.')
                  : Validators.nonNegativeNumber(v, 'Informe a quantidade.'),
            ),
            if (_mode != _Mode.minimum) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Observação (opcional)'),
              ),
            ],
            const SizedBox(height: 20),
            LoadingButton(label: 'Salvar', icon: Icons.check_rounded, onPressed: _save, loading: _loading),
          ],
        ),
      ),
    );
  }
}
