/// Exceções de domínio com mensagens claras, prontas para exibir ao usuário.
sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Dados inválidos ou incompletos. [fieldErrors] mapeia campo -> mensagem.
class ValidationException extends AppException {
  const ValidationException(super.message, {this.fieldErrors = const {}});
  final Map<String, String> fieldErrors;
}

/// Falha de autenticação (login/senha incorretos, sessão expirada etc.).
class AuthException extends AppException {
  const AuthException(super.message);
}

/// Registro não encontrado ou pertencente a outro grupo.
class NotFoundException extends AppException {
  const NotFoundException(super.message);
}

/// Operação que violaria uma regra de negócio.
class BusinessRuleException extends AppException {
  const BusinessRuleException(super.message);
}

/// Converte qualquer erro em uma mensagem amigável.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  if (error is String) return error;
  return 'Algo deu errado. Tente novamente em instantes.';
}
