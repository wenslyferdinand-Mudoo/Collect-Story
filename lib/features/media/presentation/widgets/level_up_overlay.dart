import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/theme/app_theme.dart';

/// Full-screen overlay shown when the user levels up.
/// Plays a confetti-free but cinematic animation with the new level and title.
class LevelUpOverlay extends StatefulWidget {
  const LevelUpOverlay({
    super.key,
    required this.newLevel,
    required this.newTitle,
    this.onDismiss,
  });

  final int newLevel;
  final String newTitle;
  final VoidCallback? onDismiss;

  @override
  State<LevelUpOverlay> createState() => _LevelUpOverlayState();
}

class _LevelUpOverlayState extends State<LevelUpOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDismiss?.call();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        widget.onDismiss?.call();
      },
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.85),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.emoji_events, color: AppColors.accentGold, size: 80)
                  .animate()
                  .scale(
                    begin: Offset.zero,
                    end: const Offset(1, 1),
                    duration: 600.ms,
                    curve: Curves.elasticOut,
                  )
                  .then()
                  .shimmer(duration: 1200.ms),
              const SizedBox(height: 24),
              Text(
                'NIVEAU ${widget.newLevel}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 300.ms)
                  .slideY(begin: 0.3, end: 0),
              const SizedBox(height: 12),
              Text(
                widget.newTitle,
                style: TextStyle(
                  color: AppColors.accentGold.withValues(alpha: 0.9),
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              )
                  .animate()
                  .fadeIn(duration: 500.ms, delay: 600.ms)
                  .slideY(begin: 0.3, end: 0),
              const SizedBox(height: 32),
              Text(
                'Toucher pour continuer',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 14,
                ),
              ).animate().fadeIn(duration: 800.ms, delay: 1200.ms),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a [LevelUpOverlay] as a dialog and auto-dismisses.
Future<void> showLevelUpDialog(
  BuildContext context, {
  required int newLevel,
  required String newTitle,
}) {
  return showDialog(
    context: context,
    barrierDismissible: true,
    builder: (_) => LevelUpOverlay(
      newLevel: newLevel,
      newTitle: newTitle,
      onDismiss: () => Navigator.of(context).pop(),
    ),
  );
}
