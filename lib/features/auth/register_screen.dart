import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../domain/services/validators.dart';
import '../../state/auth_controller.dart';

/// Tela 4 — Cadastro de grupo familiar.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _login = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _consent = false;
  bool _loading = false;
  String? _error;
  Map<String, String> _fieldErrors = {};

  @override
  void dispose() {
    for (final c in [_name, _login, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _fieldErrors = {});
    if (!_form.currentState!.validate()) return;
    if (!_consent) {
      setState(() => _error = 'Para continuar, confirme que leu a Política de Privacidade.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).register(
            name: _name.text,
            login: _login.text,
            password: _password.text,
            confirmPassword: _confirm.text,
          );
    } on ValidationException catch (e) {
      if (mounted) {
        setState(() {
          _fieldErrors = e.fieldErrors;
          _error = e.message;
        });
        _form.currentState!.validate();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Criar grupo familiar')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            children: [
              Text(
                'O grupo tem um único login e senha, usados por toda a família. '
                'Depois você cadastra as pessoas que usam medicamentos.',
                style: t.bodyLarge?.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: 24),
              if (_error != null) ...[
                InfoBanner.danger(message: _error!),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nome do grupo',
                  hintText: 'Ex.: Família Silva',
                  prefixIcon: Icon(Icons.groups_rounded),
                ),
                textInputAction: TextInputAction.next,
                validator: (v) => _fieldErrors['name'] ?? Validators.groupName(v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _login,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Login do grupo',
                  hintText: 'Ex.: familiasilva',
                  helperText: 'Sem espaços. Letras, números, ponto, hífen ou sublinhado.',
                  prefixIcon: Icon(Icons.person_rounded),
                ),
                textInputAction: TextInputAction.next,
                validator: (v) => _fieldErrors['login'] ?? Validators.login(v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Senha',
                  helperText: 'Pelo menos 8 caracteres, com letras e números.',
                  prefixIcon: const Icon(Icons.lock_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Mostrar senha' : 'Ocultar senha',
                    icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                textInputAction: TextInputAction.next,
                validator: (v) => _fieldErrors['password'] ?? Validators.newPassword(v),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirm,
                obscureText: _obscure,
                decoration: const InputDecoration(
                  labelText: 'Repita a senha',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                textInputAction: TextInputAction.done,
                validator: (v) =>
                    _fieldErrors['confirm'] ?? Validators.confirmPassword(v, _password.text),
              ),
              const SizedBox(height: 16),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Li e concordo com a Política de Privacidade'),
                subtitle: GestureDetector(
                  onTap: () => context.push('/privacy'),
                  child: const Text('Ver política (como seus dados são tratados)',
                      style: TextStyle(
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 20),
              LoadingButton(label: 'Criar grupo', onPressed: _submit, loading: _loading),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () => context.pushReplacement('/login'),
                  child: const Text('Já tenho um grupo · Entrar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
