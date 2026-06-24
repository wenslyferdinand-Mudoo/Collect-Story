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
    this.pushEnabled = true,
    this.streakReminder = true,
    this.badgeUnlocked = true,
    this.recommendations = false,
  });
  final bool pushEnabled;
  final bool streakReminder;
  final bool badgeUnlocked;
  final bool recommendations;

  NotificationsState copyWith({
    bool? pushEnabled,
    bool? streakReminder,
    bool? badgeUnlocked,
    bool? recommendations,
  }) =>
      NotificationsState(
        pushEnabled: pushEnabled ?? this.pushEnabled,
        streakReminder: streakReminder ?? this.streakReminder,
        badgeUnlocked: badgeUnlocked ?? this.badgeUnlocked,
        recommendations: recommendations ?? this.recommendations,
      );
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  NotificationsNotifier() : super(const NotificationsState()) {
    _restore();
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    state = NotificationsState(
      pushEnabled: p.getBool(_kPrefPushEnabled) ?? true,
      streakReminder: p.getBool(_kPrefStreakReminder) ?? true,
      badgeUnlocked: p.getBool(_kPrefBadgeUnlocked) ?? true,
      recommendations: p.getBool(_kPrefRecommendations) ?? false,
    );
  }

  Future<void> _save(String key, bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(key, value);
  }

  Future<void> setPushEnabled(bool v) async {
    state = state.copyWith(pushEnabled: v);
    await _save(_kPrefPushEnabled, v);
  }

  Future<void> setStreakReminder(bool v) async {
    state = state.copyWith(streakReminder: v);
    await _save(_kPrefStreakReminder, v);
  }

  Future<void> setBadgeUnlocked(bool v) async {
    state = state.copyWith(badgeUnlocked: v);
    await _save(_kPrefBadgeUnlocked, v);
  }

  Future<void> setRecommendations(bool v) async {
    state = state.copyWith(recommendations: v);
    await _save(_kPrefRecommendations, v);
  }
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'Notifications',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text(
              'Notifications push',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Activer ou désactiver toutes les notifications',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.pushEnabled,
            onChanged: n.setPushEnabled,
          ),
          const Divider(color: AppColors.surfaceVariant),
          SwitchListTile(
            title: const Text(
              'Rappels de streak',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Reçois un rappel pour maintenir ta série',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.streakReminder && s.pushEnabled,
            onChanged: s.pushEnabled ? n.setStreakReminder : null,
          ),
          SwitchListTile(
            title: const Text(
              'Badges débloqués',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Notifications quand tu gagnes un nouveau badge',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.badgeUnlocked && s.pushEnabled,
            onChanged: s.pushEnabled ? n.setBadgeUnlocked : null,
          ),
          SwitchListTile(
            title: const Text(
              'Recommandations',
              style: TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: const Text(
              'Suggestions personnalisées de films et séries',
              style: TextStyle(color: AppColors.textTertiary, fontSize: 12),
            ),
            value: s.recommendations && s.pushEnabled,
            onChanged: s.pushEnabled ? n.setRecommendations : null,
          ),
        ],
      ),
    );
  }
}
