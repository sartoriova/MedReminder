import 'package:flutter/material.dart';

import '../../data/models/member.dart';
import '../theme/app_colors.dart';

/// Avatar circular com as iniciais e a cor do membro.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar(this.member, {super.key, this.size = 48});

  final Member member;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: member.name,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.member(member.colorIndex), shape: BoxShape.circle),
        child: Text(
          member.initials,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.38,
          ),
        ),
      ),
    );
  }
}

/// Chip pequeno com o nome do membro e sua cor.
class MemberTag extends StatelessWidget {
  const MemberTag(this.member, {super.key});
  final Member member;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.member(member.colorIndex);
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MemberAvatar(member, size: 22),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              member.firstName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c),
            ),
          ),
        ],
      ),
    );
  }
}
