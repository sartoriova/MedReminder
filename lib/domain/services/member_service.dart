import '../../core/errors/app_exception.dart';
import '../../data/models/member.dart';
import '../../data/repositories/member_repository.dart';
import 'validators.dart';

/// Regras de negócio dos membros do grupo.
class MemberService {
  MemberService(this._repo);
  final MemberRepository _repo;

  static const paletteSize = 8;

  Future<List<Member>> list(int groupId) => _repo.list(groupId);

  Future<Member> get(int groupId, int id) async {
    final m = await _repo.find(groupId, id);
    if (m == null) throw const NotFoundException('Membro não encontrado.');
    return m;
  }

  Future<Member> create(int groupId, Member draft) async {
    final colorIndex = (await _repo.count(groupId)) % paletteSize;
    final m = Member(
      groupId: groupId,
      name: draft.name,
      relation: draft.relation,
      birthDate: draft.birthDate,
      notes: draft.notes,
      colorIndex: colorIndex,
      isDemo: draft.isDemo,
    );
    Validators.validateMember(m);
    final id = await _repo.insert(m);
    return m.copyWith(id: id);
  }

  Future<Member> update(int groupId, Member m) async {
    if (m.id == null) throw const NotFoundException('Membro não encontrado.');
    if (m.groupId != groupId) throw const NotFoundException('Membro não encontrado.');
    await get(groupId, m.id!); // garante que pertence ao grupo
    Validators.validateMember(m);
    await _repo.update(m);
    return m;
  }

  Future<int> medicationCount(int groupId, int memberId) =>
      _repo.medicationCount(groupId, memberId);

  /// Remove o membro e (em cascata) seus medicamentos e histórico.
  Future<void> delete(int groupId, int memberId) async {
    final n = await _repo.delete(groupId, memberId);
    if (n == 0) throw const NotFoundException('Membro não encontrado.');
  }
}
