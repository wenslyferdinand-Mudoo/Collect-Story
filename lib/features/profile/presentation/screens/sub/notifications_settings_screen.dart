import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/theme/app_theme.dart';

const _kPrefPushEnabled = 'notif_push_enabled';
const _kPrefStreakReminder = 'notif_streak_reminder';
const _kPrefBadgeUnlocked = 'notif_badge_unlocked';
const _kPrefRecommendations = 'notif_recommendations';

class NotificationsState {
  const NotificationsState({
    this.pushEnabled = false,
    this.streakReminder = false,
    this.badgeUnlocked = false,
    this.recommendations = false,
    this.ready = false,
  });
  final bool pushEnabled;
  final bool streakReminder;
  final bool badgeUnlocked;
  final bool recommendations;
  final bool ready;

  NotificationsState copyWith({
    bool? pushEnabled,
    bool? streakReminder,
    bool? badgeUnlocked,
    bool? recommendations,
    bool? ready,
  }) =>
      NotificationsState(
        pushEnabled: pushEnabled ?? this.pushEnabled,
        streakReminder: streakReminder ?? this.streakReminder,
        badgeUnlocked: badgeUnlocked ?? this.badgeUnlocked,
        recommendations: recommendations ?? this.recommendations,
        ready: ready ?? this.ready,
      );
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  NotificationsNotifier() : super(const NotificationsState()) {
    _ready = _restore();
  }

  late final Future<void> _ready;
  Future<void> _pending = Future<void>.value();

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) {
        return;
      }
      state = NotificationsState(
        pushEnabled: p.getBool(_kPrefPushEnabled) ?? false,
        streakReminder: p.getBool(_kPrefStreakReminder) ?? false,
        badgeUnlocked: p.getBool(_kPrefBadgeUnlocked) ?? false,
        recommendations: p.getBool(_kPrefRecommendations) ?? false,
        ready: true,
      );
    } catch (_) {
      // If storage is unavailable, never report existing preferences as active.
      if (mounted) {
        state = const NotificationsState(ready: true);
      }
    }
  }

  Future<bool> _save(
    String key,
    bool value,
    NotificationsState Function(NotificationsState) update,
  ) {
    final operation = _pending.then((_) async {
      await _ready;
      if (!mounted) {
        return false;
      }
      try {
        final p = await SharedPreferences.getInstance();
        if (!mounted || !await p.setBool(key, value)) {
          return false;
        }
        if (!mounted) {
          return false;
        }
        state = update(state);
        return true;
      } catch (_) {
        return false;
      }
    });
    _pending = operation.then<void>((_) {});
    return operation;
  }

  Future<bool> setPushEnabled(bool v) =>
      _save(_kPrefPushEnabled, v, (s) => s.copyWith(pushEnabled: v));

  Future<bool> setStreakReminder(bool v) =>
      _save(_kPrefStreakReminder, v, (s) => s.copyWith(streakReminder: v));

  Future<bool> setBadgeUnlocked(bool v) =>
      _save(_kPrefBadgeUnlocked, v, (s) => s.copyWith(badgeUnlocked: v));

  Future<bool> setRecommendations(bool v) =>
      _save(_kPrefRecommendations, v, (s) => s.copyWith(recommendations: v));
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>(
  (ref) => NotificationsNotifier(),
);

class NotificationsSettingsScreen extends ConsumerWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(notificationsProvider);
    final n = ref.read(notificationsProvider.notifier);
    Future<void> change(Future<bool> Function(bool) setter, bool value) async {
      if (!await setter(value) && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Préférence non enregistrée. Réessayez.'),),
        );
      }
    }

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(
          'Notifications',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.palette.textPrimary),
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Les notifications ne sont pas encore disponibles.',
                    style: TextStyle(
                        color: context.palette.textPrimary,
                        fontWeight: FontWeight.w600,),),
                const SizedBox(height: 8),
                Text(
                    'Vous pouvez préparer vos préférences sur cet appareil. '
                    'Aucun rappel ni message push n’est envoyé par cette version.',
                    style: TextStyle(color: context.palette.textSecondary),),
              ],
            ),
          ),
          SwitchListTile(
            title: Text(
              'Préférences de notifications',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Enregistrer les catégories souhaitées pour plus tard',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.pushEnabled,
            onChanged: s.ready ? (v) => change(n.setPushEnabled, v) : null,
          ),
          Divider(color: context.palette.surfaceVariant),
          SwitchListTile(
            title: Text(
              'Rappels de streak',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Souhait de rappel pour maintenir votre série',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.streakReminder && s.pushEnabled,
            onChanged: s.ready && s.pushEnabled
                ? (v) => change(n.setStreakReminder, v)
                : null,
          ),
          SwitchListTile(
            title: Text(
              'Badges débloqués',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Souhait de notification lors d’un nouveau badge',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.badgeUnlocked && s.pushEnabled,
            onChanged: s.ready && s.pushEnabled
                ? (v) => change(n.setBadgeUnlocked, v)
                : null,
          ),
          SwitchListTile(
            title: Text(
              'Recommandations',
              style: TextStyle(color: context.palette.textPrimary),
            ),
            subtitle: Text(
              'Souhait de suggestions de films et séries',
              style:
                  TextStyle(color: context.palette.textTertiary, fontSize: 12),
            ),
            value: s.recommendations && s.pushEnabled,
            onChanged: s.ready && s.pushEnabled
                ? (v) => change(n.setRecommendations, v)
                : null,
          ),
        ],
      ),
    );
  }
}
