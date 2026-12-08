import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';

/// Política de privacidade (LGPD).
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = [
    (
      'Quais dados tratamos',
      'Nome do grupo, login, nomes dos membros (e, se informado, data de nascimento e '
          'observações), medicamentos, horários, registros de doses e estoque. São dados '
          'de saúde, considerados sensíveis pela LGPD (Lei nº 13.709/2018).'
    ),
    (
      'Para que usamos',
      'Exclusivamente para organizar os tratamentos da sua família: gerar o cronograma, '
          'enviar lembretes, registrar doses e mostrar relatórios. Não usamos para '
          'publicidade nem para qualquer outra finalidade.'
    ),
    (
      'Onde ficam guardados',
      'Somente neste aparelho. O MedReminder não envia seus dados para servidores, '
          'nuvem ou terceiros. A senha é guardada de forma irreversível (hash PBKDF2 com '
          'salt) e a sessão fica no armazenamento seguro do sistema.'
    ),
    (
      'Seus direitos',
      'Você pode consultar e corrigir os dados a qualquer momento nas telas do app, '
          'exportar uma cópia completa (Configurações › Exportar meus dados) e excluir '
          'definitivamente o grupo e todos os dados (Perfil do grupo › Excluir grupo).'
    ),
    (
      'Base legal e consentimento',
      'O tratamento é feito com o seu consentimento, dado ao criar o grupo, para a '
          'finalidade de tutela da saúde. Você pode revogá-lo excluindo o grupo.'
    ),
    (
      'Aviso importante',
      'O MedReminder é uma ferramenta de organização de tratamentos já prescritos. '
          'Ele não prescreve, não recomenda tratamentos e não faz diagnósticos. Em caso '
          'de dúvidas sobre medicamentos, procure um profissional de saúde.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacidade e LGPD')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          const InfoBanner(
            icon: Icons.verified_user_rounded,
            color: AppColors.primary,
            background: AppColors.primarySoft,
            message: 'Seus dados ficam apenas neste aparelho e nunca são compartilhados.',
          ),
          const SizedBox(height: 8),
          for (final s in _sections) ...[
            SectionHeader(s.$1),
            Text(s.$2, style: t.bodyLarge),
          ],
        ],
      ),
    );
  }
}
