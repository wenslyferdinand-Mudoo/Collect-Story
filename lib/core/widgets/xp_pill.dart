import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';

class XpPill extends StatelessWidget {
  const XpPill({super.key, required this.xp});

  final int xp;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.xpBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: palette.accentGold
              .withValues(alpha: palette.isDark ? 0.30 : 0.20),
          width: 0.75,
        ),
      ),
      child: Text(
        '${NumberFormat.decimalPattern('fr_FR').format(xp)} XP',
        style: TextStyle(
          color: palette.accentGold,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
