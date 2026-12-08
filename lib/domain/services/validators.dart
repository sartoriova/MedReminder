import '../../core/errors/app_exception.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/dose_schedule.dart';
import '../../data/models/medication.dart';
import '../../data/models/member.dart';

/// Regras de validação compartilhadas entre telas e serviços.
///
/// As telas usam as funções `fieldX` para feedback imediato; os serviços usam
/// `validateX`, que lançam [ValidationException] com todos os erros de campo.
class Validators {
  Validators._();

  static final _loginRegex = RegExp(r'^[a-z0-9._-]+$');

  static String? groupName(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Informe o nome do grupo.';
    if (s.length < 2) return 'O nome deve ter pelo menos 2 letras.';
    if (s.length > 60) return 'Use no máximo 60 caracteres.';
    return null;
  }

  static String? login(String? v) {
    final s = (v ?? '').trim().toLowerCase();
    if (s.isEmpty) return 'Informe o login do grupo.';
    if (s.length < 3) return 'O login deve ter pelo menos 3 caracteres.';
    if (s.length > 30) return 'Use no máximo 30 caracteres.';
    if (!_loginRegex.hasMatch(s)) {
      return 'Use apenas letras sem acento, números, ponto, hífen ou sublinhado (sem espaços).';
    }
    return null;
  }

  static String? newPassword(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return 'Crie uma senha.';
    if (s.length < 8) return 'A senha deve ter pelo menos 8 caracteres.';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return 'Use letras e números na senha.';
    }
    return null;
  }

  static String? confirmPassword(String? v, String password) {
    if ((v ?? '').isEmpty) return 'Repita a senha.';
    if (v != password) return 'As senhas não são iguais.';
    return null;
  }

  static String? required(String? v, String message) =>
      (v == null || v.trim().isEmpty) ? message : null;

  static String? memberName(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Informe o nome da pessoa.';
    if (s.length < 2) return 'O nome deve ter pelo menos 2 letras.';
    if (s.length > 60) return 'Use no máximo 60 caracteres.';
    return null;
  }

  /// Converte "2,5" ou "2.5" em número. Retorna `null` se inválido.
  static double? parseNumber(String? v) {
    final s = (v ?? '').trim().replaceAll(',', '.');
    if (s.isEmpty) return null;
    return double.tryParse(s);
  }

  static String? nonNegativeNumber(String? v, String emptyMessage) {
    if ((v ?? '').trim().isEmpty) return emptyMessage;
    final n = parseNumber(v);
    if (n == null) return 'Digite um número válido.';
    if (n < 0) return 'O valor não pode ser negativo.';
    if (n > 100000) return 'Valor muito alto.';
    return null;
  }

  static String? positiveNumber(String? v, String emptyMessage) {
    final e = nonNegativeNumber(v, emptyMessage);
    if (e != null) return e;
    if (parseNumber(v)! <= 0) return 'O valor deve ser maior que zero.';
    return null;
  }

  static String? durationDays(String? v) {
    if ((v ?? '').trim().isEmpty) return 'Informe por quantos dias.';
    final n = int.tryParse(v!.trim());
    if (n == null) return 'Digite um número inteiro de dias.';
    if (n < 1) return 'A duração deve ser de pelo menos 1 dia.';
    if (n > 3650) return 'Para mais de 10 anos, escolha "Uso contínuo".';
    return null;
  }

  // ---------------------------------------------------------------------------

  static void validateMember(Member m, {DateTime? now}) {
    final errors = <String, String>{};
    final n = memberName(m.name);
    if (n != null) errors['name'] = n;
    if (m.birthDate != null && m.birthDate!.isAfter(dateOnly(now ?? DateTime.now()))) {
      errors['birthDate'] = 'A data de nascimento não pode estar no futuro.';
    }
    if (errors.isNotEmpty) {
      throw ValidationException(errors.values.first, fieldErrors: errors);
    }
  }

  static void validateMedication(Medication m) {
    final errors = <String, String>{};
    if (m.name.trim().isEmpty) errors['name'] = 'Informe o nome do medicamento.';
    if (m.name.trim().length > 80) errors['name'] = 'Use no máximo 80 caracteres.';
    if (m.dosage.trim().isEmpty) errors['dosage'] = 'Informe a dosagem (ex.: 500 mg).';
    if (m.form == AdministrationForm.outro && (m.formDescription?.trim().isEmpty ?? true)) {
      errors['formDescription'] = 'Descreva a forma de administração.';
    }
    if (m.memberId <= 0) errors['member'] = 'Escolha quem vai usar o medicamento.';
    if (m.stockQuantity < 0) errors['stock'] = 'O estoque não pode ser negativo.';
    if (m.stockMinimum < 0) errors['stockMinimum'] = 'O limite mínimo não pode ser negativo.';
    if (m.doseAmount <= 0) errors['doseAmount'] = 'A quantidade por dose deve ser maior que zero.';
    if (errors.isNotEmpty) {
      throw ValidationException(errors.values.first, fieldErrors: errors);
    }
  }

  static void validateSchedule(DoseSchedule s) {
    final errors = <String, String>{};
    if (s.timesMinutes.isEmpty) {
      errors['times'] = 'Adicione pelo menos um horário.';
    } else if (s.timesMinutes.toSet().length != s.timesMinutes.length) {
      errors['times'] = 'Há horários repetidos.';
    } else if (s.timesMinutes.any((t) => t < 0 || t >= 24 * 60)) {
      errors['times'] = 'Horário inválido.';
    }
    if (s.type == FrequencyType.interval) {
      final h = s.intervalHours;
      if (h == null || h < 1 || h > 72) {
        errors['interval'] = 'Informe um intervalo entre 1 e 72 horas.';
      }
    }
    if (s.type == FrequencyType.weekdays &&
        (s.weekdays.isEmpty || s.weekdays.any((d) => d < 1 || d > 7))) {
      errors['weekdays'] = 'Escolha pelo menos um dia da semana.';
    }
    if (s.durationDays != null && (s.durationDays! < 1 || s.durationDays! > 3650)) {
      errors['duration'] = 'Duração do tratamento inválida.';
    }
    if (errors.isNotEmpty) {
      throw ValidationException(errors.values.first, fieldErrors: errors);
    }
  }
}
