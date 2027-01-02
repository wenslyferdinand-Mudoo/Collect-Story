import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/features/profile/presentation/screens/sub/notifications_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('notification preferences are opt-in and do not claim delivery',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: AppTheme.darkTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,),
          home: const NotificationsSettingsScreen(),),
    ),);
    await tester.pumpAndSettle();
    final initial = container.read(notificationsProvider);
    expect(initial.pushEnabled, false);
    expect(initial.streakReminder, false);
    expect(initial.badgeUnlocked, false);
    expect(initial.recommendations, false);
    expect(find.text('Les notifications ne sont pas encore disponibles.'),
        findsOneWidget,);
    expect(tester.takeException(), isNull);
  });

  test('disposing during asynchronous restore is safe', () async {
    SharedPreferences.setMockInitialValues({'notif_push_enabled': true});
    final notifier = NotificationsNotifier();
    notifier.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  test('immediate preference change is not lost during restore', () async {
    SharedPreferences.setMockInitialValues(
        {'notif_push_enabled': true, 'notif_streak_reminder': true},);
    final notifier = NotificationsNotifier();
    addTearDown(notifier.dispose);
    await notifier.setPushEnabled(false);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool('notif_push_enabled'), false);
  });
  test('saved preferences survive restore and serialized rapid changes',
      () async {
    SharedPreferences.setMockInitialValues({
      'notif_push_enabled': true,
      'notif_streak_reminder': true,
      'notif_badge_unlocked': true,
      'notif_recommendations': true,
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(notificationsProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(notificationsProvider).streakReminder, true);
    final results = await Future.wait([
      notifier.setPushEnabled(false),
      notifier.setPushEnabled(true),
      notifier.setBadgeUnlocked(false),
      notifier.setRecommendations(false),
    ]);
    expect(results, everyElement(true));
    final prefs = await SharedPreferences.getInstance();
    final current = container.read(notificationsProvider);
    expect(current.pushEnabled, true);
    expect(current.streakReminder, true);
    expect(current.badgeUnlocked, false);
    expect(current.recommendations, false);
    expect(prefs.getBool('notif_push_enabled'), true);
    expect(prefs.getBool('notif_badge_unlocked'), false);
    expect(prefs.getBool('notif_recommendations'), false);
  });
}
