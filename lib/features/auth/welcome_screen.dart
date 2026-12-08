import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import 'app_logo.dart';

/// Tela 2 — Boas-vindas.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 16),
                    const Align(alignment: Alignment.centerLeft, child: AppLogo(size: 72)),
                    const SizedBox(height: 28),
                    Text('Cuide dos remédios de toda a família',
                        style: t.displaySmall?.copyWith(height: 1.15)),
                    const SizedBox(height: 12),
                    Text(
                      'Organize tratamentos, receba lembretes e acompanhe cada dose — '
                      'tudo em um só lugar, de forma simples.',
                      style: t.bodyLarge?.copyWith(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 28),
                    const _Feature(
                      icon: Icons.notifications_active_rounded,
                      title: 'Lembretes na hora certa',
                      text: 'Alertas com nome do remédio, dose e para quem é.',
                      color: AppColors.primary,
                    ),
                    const _Feature(
                      icon: Icons.family_restroom_rounded,
                      title: 'Toda a família junta',
                      text: 'Um único acesso para cuidar de várias pessoas.',
                      color: Color(0xFF3F51B5),
                    ),
                    const _Feature(
                      icon: Icons.insights_rounded,
                      title: 'Acompanhe o tratamento',
                      text: 'Histórico, estoque e gráficos de adesão.',
                      color: Color(0xFFC2185B),
                    ),
                    const SizedBox(height: 32),
                    FilledButton.icon(
                      onPressed: () => context.push('/register'),
                      icon: const Icon(Icons.group_add_rounded),
                      label: const Text('Criar grupo familiar'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/login'),
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Já tenho um grupo · Entrar'),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'O MedReminder ajuda a organizar tratamentos já prescritos. '
                      'Ele não prescreve, não recomenda medicamentos e não substitui a orientação '
                      'de profissionais de saúde.',
                      style: t.bodySmall?.copyWith(color: AppColors.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.title, required this.text, required this.color});

  final IconData icon;
  final String title;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: color, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(text, style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
