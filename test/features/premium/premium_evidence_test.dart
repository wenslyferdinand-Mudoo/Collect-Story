import 'dart:async';

import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/premium/presentation/providers/premium_provider.dart';
import 'package:collect_story/features/premium/presentation/screens/premium_paywall_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth(UserEntity user) : super(_Repo()) {
    state = AuthState.authenticated(user);
  }
}

UserEntity user({bool reported = false, DateTime? expiry}) => UserEntity(
    id: 'qa',
    email: 'qa@example.invalid',
    createdAt: DateTime.utc(2027),
    isPremium: reported,
    premiumExpiryDate: expiry,);

void main() {
  test('unverified cached premium flags never grant paid access', () {
    for (final expiry in [
      DateTime.now().subtract(const Duration(days: 1)),
      DateTime.now().add(const Duration(days: 1)),
      null,
    ]) {
      final c = ProviderContainer(overrides: [
        authProvider
            .overrideWith((ref) => _Auth(user(reported: true, expiry: expiry))),
      ],);
      try {
        expect(c.read(isPremiumProvider), isFalse);
        expect(c.read(premiumStatusProvider).active, isFalse);
        expect(c.read(premiumStatusProvider).reported, isTrue);
      } finally {
        c.dispose();
      }
    }
  });
  testWidgets('unavailable billing shows no purchase price or fake active plan',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
        overrides: [authProvider.overrideWith((ref) => _Auth(user()))],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(2)),
              child: child!,),
          home: const PremiumPaywallScreen(),
        ),),);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('4,99'), findsNothing);
    expect(find.textContaining('39,99'), findsNothing);
    expect(find.textContaining("S'abonner"), findsNothing);
    expect(find.textContaining('Achats non disponibles'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,);
  });
  testWidgets(
      'reported future expiry is still unconfirmed and checkout remains disabled',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _Auth(user(
              reported: true,
              expiry: DateTime.now().add(const Duration(days: 30)),),),),
        ],
        child: MaterialApp(
            theme: AppTheme.lightTheme, home: const PremiumPaywallScreen(),),),);
    await tester.pumpAndSettle();
    expect(find.text('Statut Premium non confirmé'), findsOneWidget);
    expect(find.textContaining('Abonnement actif'), findsNothing);
    expect(find.textContaining('Gérer'), findsNothing);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,);
  });
}
