import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../domain/services/validators.dart';
import '../../state/auth_controller.dart';
import '../../state/providers.dart';

/// Tela 19 — Perfil e informações do grupo.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _rename(BuildContext context, WidgetRef ref, String current) async {
    final ctrl = TextEditingController(text: current);
    final form = GlobalKey<FormState>();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nome do grupo'),
        content: Form(
          key: form,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            validator: Validators.groupName,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, ctrl.text);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (name == null) return;
    try {
      final g = await ref.read(authServiceProvider).renameGroup(ref.read(groupIdProvider), name);
      ref.read(authControllerProvider.notifier).updateGroup(g);
      if (context.mounted) showSuccess(context, 'Nome do grupo atualizado.');
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _deleteGroup(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: 'Excluir grupo e todos os dados?',
      message: 'Todos os membros, medicamentos, horários e históricos serão apagados '
          'definitivamente deste aparelho. Esta ação não pode ser desfeita.',
      confirmLabel: 'Continuar',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final password = await _askPassword(context, 'Confirme com a senha do grupo');
    if (password == null) return;
    try {
      await ref.read(authControllerProvider.notifier).deleteGroup(password);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<String?> _askPassword(BuildContext context, String title) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Senha'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Excluir tudo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(authControllerProvider).group;
    final dashboard = ref.watch(dashboardProvider).value;
    final t = Theme.of(context).textTheme;
    if (group == null) return const Scaffold();
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil do grupo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          AppCard(
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 40,
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(Icons.family_restroom_rounded, size: 44, color: AppColors.primary),
                ),
                const SizedBox(height: 12),
                Text(group.name, style: t.headlineSmall, textAlign: TextAlign.center),
                Text('Login: ${group.login}',
                    style: t.bodyLarge?.copyWith(color: AppColors.textMuted)),
                Text('Criado em ${Fmt.date(group.createdAt)}',
                    style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                if (dashboard != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    '${Fmt.plural(dashboard.memberCount, 'membro', 'membros')} · '
                    '${Fmt.plural(dashboard.medicationCount, 'medicamento', 'medicamentos')}',
                    style: t.titleMedium,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          const InfoBanner(
            message: 'O login e a senha são compartilhados por toda a família. '
                'Os membros não têm acesso individual.',
          ),
          const SectionHeader('Conta'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Alterar nome do grupo'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _rename(context, ref, group.name),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.password_rounded),
                  title: const Text('Alterar senha'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const _ChangePasswordSheet(),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.family_restroom_rounded),
                  title: const Text('Membros do grupo'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go('/members'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.settings_rounded),
                  title: const Text('Configurações'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/settings'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'Sair do grupo?',
                  message: 'Os lembretes deste aparelho serão desativados até você entrar novamente. '
                      'Seus dados continuam salvos.',
                  confirmLabel: 'Sair');
              if (ok) await ref.read(authControllerProvider.notifier).logout();
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sair'),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => _deleteGroup(context, ref),
            icon: const Icon(Icons.delete_forever_rounded),
            label: const Text('Excluir grupo e todos os dados'),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet();

  @override
  ConsumerState<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  Map<String, String> _errors = {};
  bool _loading = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _errors = {});
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(authServiceProvider).changePassword(ref.read(groupIdProvider),
          current: _current.text, newPassword: _new.text, confirm: _confirm.text);
      if (mounted) {
        showSuccess(context, 'Senha alterada.');
        Navigator.pop(context);
      }
    } on ValidationException catch (e) {
      setState(() => _errors = e.fieldErrors);
      _form.currentState!.validate();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text('Alterar senha', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            TextFormField(
              controller: _current,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Senha atual'),
              validator: (v) =>
                  _errors['current'] ?? ((v ?? '').isEmpty ? 'Informe a senha atual.' : null),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _new,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Nova senha', helperText: 'Pelo menos 8 caracteres, com letras e números.'),
              validator: (v) => _errors['password'] ?? Validators.newPassword(v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Repita a nova senha'),
              validator: (v) => _errors['confirm'] ?? Validators.confirmPassword(v, _new.text),
            ),
            const SizedBox(height: 20),
            LoadingButton(label: 'Salvar nova senha', onPressed: _save, loading: _loading),
          ],
        ),
      ),
    );
  }
}
