import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../domain/services/report_service.dart';
import '../../state/app_actions.dart';
import '../../state/auth_controller.dart';
import '../../state/providers.dart';
import '../doses/dose_ui.dart';

final _notificationsEnabledProvider = FutureProvider.autoDispose<bool>(
    (ref) => ref.watch(notificationGatewayProvider).notificationsEnabled());

/// Tela 5 — Página inicial / Dashboard.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(authControllerProvider).group;
    final data = ref.watch(dashboardProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(appActionsProvider).refreshOnResume(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(Fmt.weekdayLong(DateTime.now()),
                            style: t.bodyLarge?.copyWith(color: AppColors.textMuted)),
                        Text('Olá, ${group?.name ?? ''}',
                            style: t.headlineMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Configurações',
                    icon: const Icon(Icons.settings_rounded, size: 28),
                    onPressed: () => context.push('/settings'),
                  ),
                  IconButton(
                    tooltip: 'Perfil do grupo',
                    icon: const Icon(Icons.account_circle_rounded, size: 32),
                    onPressed: () => context.push('/profile'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _PermissionBanner(),
              AsyncView<DashboardData>(
                value: data,
                onRetry: () => ref.invalidate(dashboardProvider),
                builder: (d) => _Content(d: d),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionBanner extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(_notificationsEnabledProvider).value ?? true;
    if (enabled) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InfoBanner.warning(
        title: 'Lembretes desativados',
        message: 'Permita as notificações para ser avisado no horário de cada dose.',
        action: FilledButton(
          onPressed: () async {
            await ref.read(notificationGatewayProvider).requestPermissions();
            ref.invalidate(_notificationsEnabledProvider);
            await ref.read(appActionsProvider).refreshOnResume();
          },
          child: const Text('Ativar lembretes'),
        ),
      ),
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (d.memberCount == 0 || d.medicationCount == 0) return _GettingStarted(d: d);
    final weekAdh = d.week.adherence;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TodayCard(stats: d.today),
        SectionHeader('Próximas doses',
            actionLabel: 'Ver o dia', onAction: () => context.push('/home/schedule')),
        if (d.nextDoses.isEmpty)
          const AppCard(
            child: Row(children: [
              Icon(Icons.celebration_rounded, color: AppColors.success, size: 32),
              SizedBox(width: 14),
              Expanded(child: Text('Tudo em dia! Nenhuma dose pendente nas próximas horas.')),
            ]),
          )
        else
          for (final o in d.nextDoses)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DoseTile(
                occurrence: o,
                showDate: o.scheduledAt.day != DateTime.now().day,
                onTap: () => context.push(doseRoute(o)),
              ),
            ),
        if (d.lowStock.isNotEmpty || d.endingSoon.isNotEmpty) ...[
          const SectionHeader('Alertas'),
          for (final o in d.lowStock)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AlertTile(
                icon: Icons.inventory_2_rounded,
                color: AppColors.danger,
                title: 'Repor ${o.medication.name}',
                message: 'Restam ${Fmt.qty(o.medication.stockQuantity)} '
                    '${o.medication.form.unitFor(o.medication.stockQuantity)} · ${o.member.firstName}',
                onTap: () => context.push('/medications/${o.medication.id}'),
              ),
            ),
          for (final o in d.endingSoon)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AlertTile(
                icon: Icons.flag_rounded,
                color: AppColors.warning,
                title: 'Tratamento terminando',
                message: '${o.medication.name} · ${o.member.firstName} · até '
                    '${Fmt.date(o.schedule!.endDate!)}',
                onTap: () => context.push('/medications/${o.medication.id}'),
              ),
            ),
        ],
        const SectionHeader('Resumo'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            _StatTile(
              icon: Icons.medication_rounded,
              label: 'Medicamentos',
              value: '${d.medicationCount}',
              color: AppColors.primary,
              onTap: () => context.go('/medications'),
            ),
            _StatTile(
              icon: Icons.family_restroom_rounded,
              label: 'Membros',
              value: '${d.memberCount}',
              color: const Color(0xFF3F51B5),
              onTap: () => context.go('/members'),
            ),
            _StatTile(
              icon: Icons.insights_rounded,
              label: 'Adesão (7 dias)',
              value: weekAdh == null ? '—' : Fmt.percent(weekAdh),
              color: AppColors.chartTaken,
              onTap: () => context.go('/reports'),
            ),
            _StatTile(
              icon: Icons.inventory_2_rounded,
              label: 'Estoque baixo',
              value: '${d.lowStock.length}',
              color: d.lowStock.isEmpty ? AppColors.success : AppColors.danger,
              onTap: () => context.push('/home/stock'),
            ),
          ],
        ),
        const SectionHeader('Atalhos'),
        Row(
          children: [
            Expanded(
                child: _Shortcut(
                    icon: Icons.calendar_month_rounded,
                    label: 'Cronograma',
                    onTap: () => context.push('/home/schedule'))),
            const SizedBox(width: 10),
            Expanded(
                child: _Shortcut(
                    icon: Icons.history_rounded,
                    label: 'Histórico',
                    onTap: () => context.push('/home/history'))),
            const SizedBox(width: 10),
            Expanded(
                child: _Shortcut(
                    icon: Icons.inventory_2_rounded,
                    label: 'Estoque',
                    onTap: () => context.push('/home/stock'))),
          ],
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.stats});
  final DoseStats stats;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final total = stats.total;
    final progress = total == 0 ? 0.0 : stats.taken / total;
    return Material(
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/home/schedule'),
        child: Ink(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0E8C85), AppColors.primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    height: 92,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 10,
                          strokeCap: StrokeCap.round,
                          color: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.22),
                        ),
                        Center(
                          child: Text('${stats.taken}/$total',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Doses de hoje',
                            style: t.titleLarge?.copyWith(color: Colors.white)),
                        const SizedBox(height: 4),
                        Text(
                          total == 0
                              ? 'Nenhuma dose programada para hoje.'
                              : stats.pending == 0
                                  ? 'Todas as doses do dia foram registradas.'
                                  : '${Fmt.plural(stats.pending, 'dose pendente', 'doses pendentes')} hoje.',
                          style: t.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.92)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _Count(label: 'Programadas', value: total, icon: Icons.event_note_rounded),
                  _Count(label: 'Tomadas', value: stats.taken, icon: Icons.check_circle_rounded),
                  _Count(label: 'Pendentes', value: stats.pending, icon: Icons.schedule_rounded),
                  _Count(label: 'Esquecidas', value: stats.missed, icon: Icons.cancel_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value, required this.icon});
  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        label: '$label: $value',
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              Text('$value',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              FittedBox(
                child: Text(label,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: color, size: 30),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(child: Text(value, style: t.headlineMedium)),
              Text(label,
                  style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      onTap: onTap,
      borderColor: color.withValues(alpha: 0.4),
      child: Row(
        children: [
          IconBadge(icon, color: color, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(message, style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary, size: 30),
          const SizedBox(height: 6),
          FittedBox(
            child: Text(label,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _GettingStarted extends ConsumerWidget {
  const _GettingStarted({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final hasMembers = d.memberCount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text('Vamos começar', style: t.headlineSmall),
        const SizedBox(height: 4),
        Text('Dois passos e os lembretes já começam a funcionar.',
            style: t.bodyLarge?.copyWith(color: AppColors.textMuted)),
        const SizedBox(height: 16),
        _StepCard(
          number: 1,
          done: hasMembers,
          title: 'Cadastre as pessoas',
          message: 'Quem da família usa medicamentos.',
          buttonLabel: 'Adicionar membro',
          onTap: () => context.push('/members/new'),
        ),
        const SizedBox(height: 12),
        _StepCard(
          number: 2,
          done: false,
          title: 'Cadastre os medicamentos',
          message: 'Nome, dosagem, horários e estoque.',
          buttonLabel: 'Cadastrar medicamento',
          onTap: hasMembers ? () => context.push('/medications/new') : null,
        ),
        const SizedBox(height: 24),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.science_rounded, color: AppColors.secondary),
                const SizedBox(width: 8),
                Text('Quer só conhecer o app?', style: t.titleMedium),
              ]),
              const SizedBox(height: 6),
              Text(
                'Carregue uma família de exemplo com medicamentos e histórico. '
                'Você pode removê-la depois em Configurações.',
                style: t.bodyMedium?.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    await ref.read(appActionsProvider).seedDemo();
                    if (context.mounted) showSuccess(context, 'Dados de demonstração carregados.');
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
                icon: const Icon(Icons.download_rounded),
                label: const Text('Carregar demonstração'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.done,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onTap,
  });

  final int number;
  final bool done;
  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: done ? AppColors.success : AppColors.primarySoft,
                child: done
                    ? const Icon(Icons.check_rounded, color: Colors.white)
                    : Text('$number',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, color: AppColors.primaryDark, fontSize: 18)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Text(message, style: t.bodyMedium?.copyWith(color: AppColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          if (!done) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.add_rounded),
                label: Text(buttonLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
