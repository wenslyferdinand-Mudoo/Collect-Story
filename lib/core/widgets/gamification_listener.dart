import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/badge_entity.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../theme/app_theme.dart';

/// Wraps the app's body and surfaces a SnackBar / banner whenever the
/// hydrated [UserEntity] reveals a level-up or a freshly unlocked badge.
///
/// Detection is done by comparing the previous and next `AuthState.user`
/// snapshots. The Firestore live stream in `AuthNotifier` is the trigger.
class GamificationListener extends ConsumerStatefulWidget {
  const GamificationListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<GamificationListener> createState() =>
      _GamificationListenerState();
}

class _GamificationListenerState extends ConsumerState<GamificationListener> {
  int? _lastLevel;
  Set<String> _lastBadgeIds = const <String>{};

  void _showLevelUp(BuildContext context, int level) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: context.palette.surface,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: context.palette.primary),
          ),
          content: Row(
            children: [
              Icon(
                Icons.military_tech_rounded,
                color: context.palette.accentGold,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Niveau $level atteint !',
                  style: TextStyle(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  void _showBadgeUnlocked(BuildContext context, BadgeEntity badge) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: context.palette.surface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.palette.accentGold),
        ),
        content: Row(
          children: [
            Icon(Icons.emoji_events_rounded, color: context.palette.accentGold),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Badge débloqué !',
                    style: TextStyle(
                      color: context.palette.accentGold,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    badge.name,
                    style: TextStyle(
                      color: context.palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      final user = next.user;
      if (user == null) {
        // Reset baselines on sign-out so next login doesn't replay events.
        _lastLevel = null;
        _lastBadgeIds = const <String>{};
        return;
      }

      // First-time hydration: just snapshot, never show notifications.
      if (_lastLevel == null) {
        _lastLevel = user.currentLevel;
        _lastBadgeIds = user.badges.map((b) => b.id).toSet();
        return;
      }

      // Level up
      if (user.currentLevel > _lastLevel!) {
        _showLevelUp(context, user.currentLevel);
        _lastLevel = user.currentLevel;
      } else {
        _lastLevel = user.currentLevel;
      }

      // New badges
      final ids = user.badges.map((b) => b.id).toSet();
      final newlyUnlocked = ids.difference(_lastBadgeIds);
      if (newlyUnlocked.isNotEmpty) {
        for (final id in newlyUnlocked) {
          final badge = user.badges.firstWhere(
            (b) => b.id == id,
            orElse: () =>
                BadgeEntity.getById(id) ??
                BadgeEntity(
                  id: id,
                  name: id,
                  description: '',
                  iconPath: '',
                ),
          );
          _showBadgeUnlocked(context, badge);
        }
        _lastBadgeIds = ids;
      }
    });

    return widget.child;
  }
}
