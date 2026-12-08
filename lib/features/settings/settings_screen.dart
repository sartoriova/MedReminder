import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../domain/services/settings_service.dart';
import '../../state/app_actions.dart';
import '../../state/providers.dart';

/// Tela 18 — Configurações.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _save(BuildContext context, WidgetRef ref, AppSettings s) async {
    try {
      await ref.read(appActionsProvider).saveSettings(s);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(currentSettingsProvider);
    final hasDemo = ref.watch(hasDemoDataProvider).value ?? false;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const SectionHeader('Lembretes'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  value: s.remindersEnabled,
                  onChanged: (v) => _save(context, ref, s.copyWith(remindersEnabled: v)),
                  secondary: const Icon(Icons.notifications_active_rounded),
                  title: const Text('Lembretes de doses'),
                  subtitle: const Text('Avisar no horário de cada dose'),
                ),
                const Divider(),
                _ChoiceTile<int>(
                  icon: Icons.snooze_rounded,
                  title: 'Tempo ao adiar',
                  value: s.snoozeMinutes,
                  options: const {5: '5 minutos', 10: '10 minutos', 15: '15 minutos', 30: '30 minutos', 60: '1 hora'},
                  onChanged: (v) => _save(context, ref, s.copyWith(snoozeMinutes: v)),
                ),
                const Divider(),
                _ChoiceTile<int>(
                  icon: Icons.timer_off_rounded,
                  title: 'Considerar esquecida após',
                  subtitle: 'Tempo sem confirmação depois do horário',
                  value: s.missedAfterMinutes,
                  options: const {60: '1 hora', 120: '2 horas', 180: '3 horas', 360: '6 horas', 720: '12 horas'},
                  onChanged: (v) => _save(context, ref, s.copyWith(missedAfterMinutes: v)),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.verified_rounded),
                  title: const Text('Permissões de notificação'),
                  subtitle: const Text('Permitir avisos e alarmes no horário exato'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final ok = await ref.read(notificationGatewayProvider).requestPermissions();
                    await ref.read(appActionsProvider).refreshOnResume();
                    if (!context.mounted) return;
                    ok
                        ? showSuccess(context, 'Notificações permitidas.')
                        : showError(context,
                            'As notificações estão bloqueadas. Ative-as nas configurações do aparelho.');
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.notifications_rounded),
                  title: const Text('Testar notificação'),
                  subtitle: const Text('Mostra um aviso agora para conferir'),
                  onTap: () async {
                    await ref.read(notificationGatewayProvider).show(
                        999001, 'MedReminder', 'As notificações estão funcionando.');
                    if (context.mounted) showSuccess(context, 'Notificação de teste enviada.');
                  },
                ),
              ],
            ),
          ),
          const SectionHeader('Alertas'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  value: s.lowStockAlerts,
                  onChanged: (v) => _save(context, ref, s.copyWith(lowStockAlerts: v)),
                  secondary: const Icon(Icons.inventory_2_rounded),
                  title: const Text('Estoque baixo'),
                  subtitle: const Text('Avisar quando chegar ao limite mínimo'),
                ),
                const Divider(),
                SwitchListTile(
                  value: s.endingAlerts,
                  onChanged: (v) => _save(context, ref, s.copyWith(endingAlerts: v)),
                  secondary: const Icon(Icons.flag_rounded),
                  title: const Text('Fim do tratamento'),
                  subtitle: const Text('Avisar um dia antes do término'),
                ),
                const Divider(),
                _ChoiceTile<int>(
                  icon: Icons.event_busy_rounded,
                  title: 'Destacar tratamento perto do fim',
                  value: s.endingSoonDays,
                  options: const {2: '2 dias antes', 3: '3 dias antes', 5: '5 dias antes', 7: '7 dias antes'},
                  onChanged: (v) => _save(context, ref, s.copyWith(endingSoonDays: v)),
                ),
              ],
            ),
          ),
          const SectionHeader('Acessibilidade'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  const Icon(Icons.format_size_rounded, color: AppColors.primary),
                  const SizedBox(width: 12),
                  Text('Tamanho do texto', style: t.titleMedium),
                ]),
                const SizedBox(height: 12),
                SegmentedButton<double>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 1.0, label: Text('Normal')),
                    ButtonSegment(value: 1.15, label: Text('Grande')),
                    ButtonSegment(value: 1.3, label: Text('Maior')),
                  ],
                  selected: {s.textScale},
                  onSelectionChanged: (v) => _save(context, ref, s.copyWith(textScale: v.first)),
                ),
              ],
            ),
          ),
          const SectionHeader('Seus dados'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_rounded),
                  title: const Text('Privacidade e LGPD'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/privacy'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.file_download_rounded),
                  title: const Text('Exportar meus dados'),
                  subtitle: const Text('Copia todos os dados do grupo (JSON)'),
                  onTap: () async {
                    final json = await ref
                        .read(dataExportServiceProvider)
                        .exportJson(ref.read(groupIdProvider));
                    await Clipboard.setData(ClipboardData(text: json));
                    if (context.mounted) {
                      showSuccess(context, 'Dados copiados. Cole em um e-mail ou arquivo para guardar.');
                    }
                  },
                ),
                const Divider(),
                if (!hasDemo)
                  ListTile(
                    leading: const Icon(Icons.science_rounded),
                    title: const Text('Carregar dados de demonstração'),
                    subtitle: const Text('Família de exemplo com medicamentos e histórico'),
                    onTap: () async {
                      await ref.read(appActionsProvider).seedDemo();
                      if (context.mounted) showSuccess(context, 'Dados de demonstração carregados.');
                    },
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.delete_sweep_rounded, color: AppColors.danger),
                    title: const Text('Remover dados de demonstração'),
                    subtitle: const Text('Apaga os membros de exemplo e tudo ligado a eles'),
                    onTap: () async {
                      final ok = await confirmDialog(context,
                          title: 'Remover demonstração?',
                          message: 'Os membros de exemplo, seus medicamentos e históricos serão '
                              'apagados. Seus próprios dados não são afetados.',
                          confirmLabel: 'Remover',
                          destructive: true);
                      if (!ok) return;
                      await ref.read(appActionsProvider).removeDemo();
                      if (context.mounted) showSuccess(context, 'Dados de demonstração removidos.');
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'MedReminder 1.0 · Ferramenta de organização de tratamentos já prescritos. '
            'Não substitui orientação médica.',
            style: t.bodySmall?.copyWith(color: AppColors.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text([?subtitle, options[value] ?? '$value'].join('\n')),
      isThreeLine: subtitle != null,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final v = await showModalBottomSheet<T>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                ),
                RadioGroup<T>(
                  groupValue: value,
                  onChanged: (v) => Navigator.pop(ctx, v),
                  child: Column(
                    children: [
                      for (final e in options.entries)
                        RadioListTile<T>(value: e.key, title: Text(e.value)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
        if (v != null && v != value) onChanged(v);
      },
    );
  }
}
