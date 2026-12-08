import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Marca do MedReminder: cápsula com selo de relógio.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MedReminder',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                gradient: onDark
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFF14A39A), AppColors.primaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                color: onDark ? Colors.white : null,
                borderRadius: BorderRadius.circular(size * 0.3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: size * 0.25,
                    offset: Offset(0, size * 0.08),
                  ),
                ],
              ),
              child: Icon(Icons.medication_rounded,
                  size: size * 0.58, color: onDark ? AppColors.primary : Colors.white),
            ),
            Positioned(
              right: -size * 0.08,
              bottom: -size * 0.08,
              child: Container(
                width: size * 0.42,
                height: size * 0.42,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB547),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: onDark ? AppColors.primary : Colors.white, width: size * 0.04),
                ),
                child: Icon(Icons.alarm_rounded, size: size * 0.24, color: AppColors.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
