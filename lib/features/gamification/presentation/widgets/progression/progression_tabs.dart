import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';

enum ProgressionTab { overview, statistics, goals, badges, activity }

class ProgressionTabs extends StatelessWidget {
  const ProgressionTabs({super.key, required this.value, required this.onChanged});

  final ProgressionTab value;
  final ValueChanged<ProgressionTab> onChanged;

  @override
  Widget build(BuildContext context) {
    const tabs = <(ProgressionTab, String)>[
      (ProgressionTab.overview, 'Aperçu'),
      (ProgressionTab.statistics, 'Statistiques'),
      (ProgressionTab.goals, 'Objectifs'),
      (ProgressionTab.badges, 'Badges'),
      (ProgressionTab.activity, 'Activité'),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF15181E),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFF2A2E35)),
      ),
      child: Row(
        children: tabs
            .map(
              (tab) => Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onChanged(tab.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      gradient: tab.$1 == value
                          ? const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x6637181D), Color(0x66301015)],
                            )
                          : null,
                      color: tab.$1 == value ? null : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tab.$2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: tab.$1 == value
                              ? AppColors.primary
                              : AppColors.textSecondary,
                          fontWeight: tab.$1 == value
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontSize: 11,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}
