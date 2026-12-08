# MedReminder

Aplicativo Flutter (Android e iOS) para organizar e lembrar medicamentos de toda a família.
Grupos familiares com um login compartilhado, membros sem credenciais próprias, CRUD de
medicamentos, cronograma automático, lembretes locais com ações (**Tomei / Adiar / Esqueci**),
histórico, controle de estoque, dashboard e relatórios com gráficos.

> O MedReminder organiza tratamentos **já prescritos**. Ele não prescreve, não recomenda
> tratamentos nem faz diagnósticos.

## Como executar

Pré-requisitos: Flutter 3.44+ (Dart 3.12+), Android SDK 37 (compileSdk) e, para iOS, Xcode 26+.

```bash
flutter pub get
flutter run                 # aparelho/emulador conectado
flutter build apk --release # gera o APK Android
flutter test                # testes automatizados
```

Na primeira abertura:

1. **Criar grupo familiar** (nome, login e senha).
2. Permitir as notificações quando o app pedir. No Android 12+, permita também
   **Alarmes e lembretes** (Configurações › Permissões de notificação) para que os avisos
   cheguem no minuto exato.
3. Cadastrar os **membros** e depois os **medicamentos**.

### Dados de demonstração

Para conhecer o app sem digitar dados, use **Início › Carregar demonstração** (ou
**Configurações › Carregar dados de demonstração**). Isso cria a família "Silva" com
medicamentos, um estoque baixo, um tratamento perto do fim e histórico dos últimos dias.

**Para remover:** use **Configurações › Remover dados de demonstração**. Os membros de
exemplo (marcados com `is_demo = 1`) são apagados e, em cascata, os medicamentos e os
históricos deles. Seus próprios dados não são afetados. O código está em
`lib/domain/services/demo_data_service.dart`.

## Arquitetura

```
lib/
  core/            tema, cores, formatação, widgets reutilizáveis, erros
  data/
    db/            SQLite: esquema (FKs + índices) e acesso
    models/        Group, Member, Medication, DoseSchedule, DoseLog, StockMovement
    repositories/  consultas SQL (sempre filtradas por group_id)
    session/       token da sessão no armazenamento seguro
  domain/
    security/      hash de senha PBKDF2-HMAC-SHA256
    services/      regras de negócio: auth, membros, medicamentos, cronograma,
                   doses, estoque, relatórios, preferências, exportação (LGPD)
  notifications/   planejador (puro), gateway do plugin, orquestrador e handler em 2º plano
  state/           providers Riverpod e casos de uso chamados pelas telas
  features/        telas (uma pasta por área)
  router.dart      go_router com barra inferior (Início, Remédios, Membros, Relatórios)
```

- **Interface → estado (Riverpod) → serviços (regras) → repositórios (SQL).** As telas não
  acessam o banco diretamente.
- **Persistência:** SQLite (`sqflite`), local e offline. Os repositórios isolam o SQL, o que
  deixa a arquitetura pronta para trocar a fonte de dados por uma API no futuro.
- **Atualização imediata:** toda alteração no banco emite um evento (`AppDatabase.changes`)
  e as consultas da interface são refeitas automaticamente.

### Banco de dados

| Tabela | Relacionamento |
|---|---|
| `groups` | login único (sem diferenciar maiúsculas), hash + salt + iterações da senha |
| `sessions` | apenas o **hash** do token de sessão |
| `members` | N:1 grupo |
| `medications` | N:1 grupo; N:1 membro por **FK composta `(member_id, group_id)`**, que impede vincular um membro de outro grupo |
| `dose_schedules` | 1:1 medicamento (frequência, horários, início, duração, término) |
| `dose_logs` | N:1 medicamento; único por `(medication_id, scheduled_at)` |
| `stock_movements` | N:1 medicamento (entradas e saídas para auditoria) |
| `app_settings` | preferências por grupo |

Todas as FKs usam `ON DELETE CASCADE`, com `PRAGMA foreign_keys = ON`. Há índices em
`(group_id, scheduled_at)` para que o histórico responda rapidamente.

### Regras principais

- O cronograma é **gerado** a partir da programação: todos os dias em horários fixos, a cada X
  horas ou em dias da semana. Ex.: 08:00, 14:00 e 20:00 por 5 dias = 15 doses.
- **Tomada** desconta do estoque a quantidade por dose. **Adiada** e **esquecida** não
  descontam. Se uma dose "tomada" for alterada ou desfeita, o valor é devolvido ao estoque.
  Uma dose adiada só conta como tomada depois de confirmada.
- Uma dose sem registro após a tolerância (padrão: 3h, configurável) passa a ser
  **esquecida**. Uma adiada não confirmada também, após o novo horário mais a tolerância.
- Ao atingir o **limite mínimo** de estoque, o app mostra um alerta e envia uma notificação.
  Tratamentos **perto do fim** aparecem no dashboard e recebem um aviso no dia anterior ao término.
- Alterar horários não reescreve o passado: o novo cronograma vale a partir da alteração
  (`tracking_from`).

### Notificações

- Lembretes **locais** (`flutter_local_notifications`) com alarme exato. Não dependem de
  internet nem de push e funcionam com o app fechado.
- As ações **Tomei / Adiar / Esqueci** funcionam direto na notificação, inclusive com o app
  fechado (handler em isolate de segundo plano com acesso ao banco).
- Os lembretes são reagendados ao abrir o app, ao registrar doses e ao alterar medicamentos.
  No Android também são reagendados após reiniciar o aparelho (`BOOT_COMPLETED`).

## Segurança e LGPD

- Senha com **PBKDF2-HMAC-SHA256** (60.000 iterações, salt aleatório de 16 bytes, comparação
  em tempo constante). Bloqueio temporário após 5 tentativas erradas.
- Sessão: token aleatório no **Keystore/Keychain**. O banco guarda apenas o hash do token.
- Toda consulta é filtrada pelo grupo autenticado, e a FK composta garante o isolamento
  também no banco.
- Dados apenas no aparelho, com `android:allowBackup="false"`. Tela de **Privacidade** com
  consentimento no cadastro, **exportação** dos dados (JSON) e **exclusão definitiva** do
  grupo (Perfil › Excluir grupo).

## Testes

`flutter test` executa os testes com SQLite real (via `sqflite_common_ffi`):

| Arquivo | Cobertura |
|---|---|
| `auth_test.dart` | cadastro, login, sessão, hash, bloqueio, troca de senha, isolamento entre grupos, exclusão (LGPD) |
| `members_test.dart` | cadastro/edição/remoção, validação, exclusão em cascata |
| `medications_test.dart` | CRUD, campos obrigatórios, vínculo com membro (serviço e FK), busca |
| `schedule_generator_test.dart` | geração do cronograma (horários fixos, intervalo, dias da semana, contínuo) |
| `doses_stock_test.dart` | registro de doses, regras de estoque, esquecidas automáticas, desempenho do histórico (< 2s) |
| `reports_test.dart` | dashboard e relatórios (adesão geral e por membro, estoque, fim de tratamento) |
| `notifications_test.dart` | planejamento dos lembretes, ações da notificação, alerta de estoque, limites |
| `persistence_test.dart` | dados e sessão preservados ao fechar e reabrir o app |
| `widget_test.dart` | mensagens de validação das telas de login e cadastro |

## Limitações conhecidas

- O Android limita a quantidade de alarmes por app e o iOS mantém só 64 notificações
  pendentes. Por isso o app agenda as próximas doses (até 300 no Android e 60 no iOS, em até
  30 dias) e reagenda sempre que é aberto ou que uma dose é registrada. Se o app ficar muito
  tempo sem ser aberto e sem interação nas notificações, os lembretes mais distantes podem
  não estar agendados.
- Alguns fabricantes (Xiaomi, Samsung etc.) aplicam economia de bateria agressiva. Pode ser
  necessário liberar o MedReminder nas configurações de bateria do aparelho.
- Sem sincronização em nuvem nesta versão (fora do escopo). Cada aparelho tem seus próprios dados.
