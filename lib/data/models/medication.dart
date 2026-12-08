import '../../core/utils/date_utils.dart';

/// Formas de administração suportadas.
enum AdministrationForm {
  comprimido('Comprimido', 'comprimido', 'comprimidos'),
  capsula('Cápsula', 'cápsula', 'cápsulas'),
  gotas('Gotas', 'gota', 'gotas'),
  xarope('Xarope', 'ml', 'ml'),
  pomada('Pomada', 'aplicação', 'aplicações'),
  injecao('Injeção', 'dose', 'doses'),
  inalacao('Inalação', 'jato', 'jatos'),
  outro('Outro', 'unidade', 'unidades');

  const AdministrationForm(this.label, this.unitSingular, this.unitPlural);

  final String label;
  final String unitSingular;
  final String unitPlural;

  String unitFor(double qty) => qty == 1 ? unitSingular : unitPlural;

  static AdministrationForm fromName(String name) =>
      AdministrationForm.values.firstWhere((f) => f.name == name,
          orElse: () => AdministrationForm.outro);
}

/// Medicamento de um membro. O estoque é individual por medicamento.
class Medication {
  const Medication({
    this.id,
    required this.groupId,
    required this.memberId,
    required this.name,
    required this.dosage,
    required this.form,
    this.formDescription,
    this.instructions,
    required this.stockQuantity,
    this.stockMinimum = 0,
    this.doseAmount = 1,
    this.active = true,
    this._createdAt,
    this._updatedAt,
  });

  final int? id;
  final int groupId;
  final int memberId;
  final String name;

  /// Ex.: "500 mg", "20 gotas", "5 ml".
  final String dosage;
  final AdministrationForm form;

  /// Descrição livre quando [form] é [AdministrationForm.outro].
  final String? formDescription;

  /// Observações do tratamento já prescrito (ex.: "tomar após as refeições").
  final String? instructions;

  /// Quantidade disponível, na unidade da forma de administração.
  final double stockQuantity;

  /// Limite mínimo: ao atingir ou ficar abaixo, alerta de reposição.
  final double stockMinimum;

  /// Quantidade consumida do estoque a cada dose tomada.
  final double doseAmount;
  final bool active;
  final DateTime? _createdAt;
  final DateTime? _updatedAt;

  DateTime get createdAt => _createdAt ?? DateTime.now();
  DateTime get updatedAt => _updatedAt ?? DateTime.now();

  String get formLabel =>
      form == AdministrationForm.outro && (formDescription?.isNotEmpty ?? false)
          ? formDescription!
          : form.label;

  bool get isLowStock => stockQuantity <= stockMinimum;

  /// Doses restantes no estoque atual.
  int get dosesRemaining => doseAmount <= 0 ? 0 : (stockQuantity / doseAmount).floor();

  factory Medication.fromMap(Map<String, Object?> m) => Medication(
        id: m['id'] as int,
        groupId: m['group_id'] as int,
        memberId: m['member_id'] as int,
        name: m['name'] as String,
        dosage: m['dosage'] as String,
        form: AdministrationForm.fromName(m['form'] as String),
        formDescription: m['form_description'] as String?,
        instructions: m['instructions'] as String?,
        stockQuantity: (m['stock_quantity'] as num).toDouble(),
        stockMinimum: (m['stock_minimum'] as num).toDouble(),
        doseAmount: (m['dose_amount'] as num).toDouble(),
        active: (m['active'] as int) == 1,
        createdAt: fromDbDateTime(m['created_at'] as String),
        updatedAt: fromDbDateTime(m['updated_at'] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'group_id': groupId,
        'member_id': memberId,
        'name': name.trim(),
        'dosage': dosage.trim(),
        'form': form.name,
        'form_description':
            (formDescription?.trim().isEmpty ?? true) ? null : formDescription!.trim(),
        'instructions':
            (instructions?.trim().isEmpty ?? true) ? null : instructions!.trim(),
        'stock_quantity': stockQuantity,
        'stock_minimum': stockMinimum,
        'dose_amount': doseAmount,
        'active': active ? 1 : 0,
        'created_at': toDbDateTime(createdAt),
        'updated_at': toDbDateTime(updatedAt),
      };

  Medication copyWith({
    int? id,
    int? memberId,
    String? name,
    String? dosage,
    AdministrationForm? form,
    String? formDescription,
    String? instructions,
    double? stockQuantity,
    double? stockMinimum,
    double? doseAmount,
    bool? active,
    DateTime? updatedAt,
  }) =>
      Medication(
        id: id ?? this.id,
        groupId: groupId,
        memberId: memberId ?? this.memberId,
        name: name ?? this.name,
        dosage: dosage ?? this.dosage,
        form: form ?? this.form,
        formDescription: formDescription ?? this.formDescription,
        instructions: instructions ?? this.instructions,
        stockQuantity: stockQuantity ?? this.stockQuantity,
        stockMinimum: stockMinimum ?? this.stockMinimum,
        doseAmount: doseAmount ?? this.doseAmount,
        active: active ?? this.active,
        createdAt: _createdAt,
        updatedAt: updatedAt ?? _updatedAt,
      );
}
