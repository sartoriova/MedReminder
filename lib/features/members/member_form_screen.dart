import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/member.dart';
import '../../domain/services/validators.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';

/// Tela 7 — Cadastro / edição de membro.
class MemberFormScreen extends ConsumerStatefulWidget {
  const MemberFormScreen({super.key, this.memberId});

  final int? memberId;

  @override
  ConsumerState<MemberFormScreen> createState() => _MemberFormScreenState();
}

class _MemberFormScreenState extends ConsumerState<MemberFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _relation = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _birth;
  Member? _original;
  bool _loading = false;
  bool _loaded = false;

  static const _relations = ['Eu', 'Mãe', 'Pai', 'Filho(a)', 'Cônjuge', 'Avó', 'Avô', 'Irmã(o)'];

  bool get _editing => widget.memberId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) {
      ref.read(memberServiceProvider).get(ref.read(groupIdProvider), widget.memberId!).then((m) {
        if (!mounted) return;
        setState(() {
          _original = m;
          _name.text = m.name;
          _relation.text = m.relation ?? '';
          _notes.text = m.notes ?? '';
          _birth = m.birthDate;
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
    _name.dispose();
    _relation.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Data de nascimento',
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (d != null) setState(() => _birth = d);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final actions = ref.read(appActionsProvider);
    try {
      if (_editing) {
        final m = Member(
          id: _original!.id,
          groupId: _original!.groupId,
          name: _name.text,
          relation: _relation.text,
          birthDate: _birth,
          notes: _notes.text,
          colorIndex: _original!.colorIndex,
          isDemo: _original!.isDemo,
          createdAt: _original!.createdAt,
        );
        await actions.updateMember(m);
        if (mounted) {
          showSuccess(context, 'Dados de ${m.firstName} atualizados.');
          context.pop();
        }
      } else {
        final m = await actions.createMember(Member(
          groupId: ref.read(groupIdProvider),
          name: _name.text,
          relation: _relation.text,
          birthDate: _birth,
          notes: _notes.text,
        ));
        if (mounted) {
          showSuccess(context, '${m.firstName} foi adicionado(a) ao grupo.');
          context.pop(m.id);
        }
      }
    } on ValidationException catch (e) {
      if (mounted) showError(context, e);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Editar membro' : 'Novo membro')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nome *',
                      hintText: 'Ex.: Maria Silva',
                      prefixIcon: Icon(Icons.badge_rounded),
                    ),
                    validator: Validators.memberName,
                  ),
                  const SizedBox(height: 20),
                  Text('Parentesco (opcional)', style: t.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final r in _relations)
                        ChoiceChip(
                          label: Text(r, style: TextStyle(color: Colors.black),),
                          selected: _relation.text == r,
                          onSelected: (s) => setState(() => _relation.text = s ? r : ''),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _relation,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Ou escreva o parentesco',
                      prefixIcon: Icon(Icons.family_restroom_rounded),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickBirth,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Data de nascimento (opcional)',
                        prefixIcon: const Icon(Icons.cake_rounded),
                        suffixIcon: _birth == null
                            ? const Icon(Icons.calendar_month_rounded)
                            : IconButton(
                                tooltip: 'Limpar data',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(() => _birth = null),
                              ),
                      ),
                      child: Text(_birth == null ? 'Toque para escolher' : Fmt.date(_birth!),
                          style: t.bodyLarge),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _notes,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Observações (opcional)',
                      hintText: 'Ex.: alergias informadas pelo médico',
                      prefixIcon: Icon(Icons.notes_rounded),
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 28),
                  LoadingButton(
                    label: _editing ? 'Salvar alterações' : 'Adicionar membro',
                    icon: Icons.check_rounded,
                    onPressed: _save,
                    loading: _loading,
                  ),
                ],
              ),
            ),
    );
  }
}
