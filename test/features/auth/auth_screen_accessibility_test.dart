import 'package:collect_story/core/theme/app_theme.dart';
import 'package:collect_story/data/repositories/auth_repository_impl.dart';
import 'package:collect_story/domain/entities/user_entity.dart';
import 'package:collect_story/features/auth/presentation/providers/auth_provider.dart';
import 'package:collect_story/features/auth/presentation/screens/login_screen.dart';
import 'package:collect_story/features/auth/presentation/screens/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends Fake implements AuthRepositoryImpl {
  @override
  Stream<UserEntity?> get authStateChanges => const Stream.empty();
}

class _Auth extends AuthNotifier {
  _Auth() : super(_Repo()) {
    state = AuthState.unauthenticated();
  }
  int googleCalls = 0;
  String? resetAddress;
  @override
  Future<bool> resetPassword(String email) async {
    resetAddress = email;
    return true;
  }
  @override
  Future<void> signInWithGoogle() async {
    googleCalls++;
    state = AuthState.loading();
  }
}

Widget _app(Widget child, _Auth auth, {bool light = false}) => ProviderScope(
      overrides: [authProvider.overrideWith((ref) => auth)],
      child: MaterialApp(
        theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder: (context, content) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: content!,
        ),
        home: child,
      ),
    );

void _compact(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  for (final light in [false, true]) {
    testWidgets('login and password recovery work at 320dp 2x light=$light', (tester) async {
      _compact(tester);
      final auth = _Auth();
      await tester.pumpWidget(_app(const LoginScreen(), auth, light: light));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'compact login');
      final google = find.text('Continuer avec Google');
      await tester.scrollUntilVisible(google, 180, scrollable: find.byType(Scrollable).first);
      expect(google, findsOneWidget);
      expect(find.text('Connexion Apple bientôt disponible'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Mot de passe oublié ?'), -180, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Mot de passe oublié ?'));
      await tester.tap(find.text('Mot de passe oublié ?'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'password dialog with keyboard');
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('Google cannot be tapped twice and Apple is not a fake action', (tester) async {
    _compact(tester);
    final auth = _Auth();
    await tester.pumpWidget(_app(const LoginScreen(), auth));
    final google = find.text('Continuer avec Google');
    await tester.scrollUntilVisible(google, 180, scrollable: find.byType(Scrollable).first);
    await tester.tap(google);
    await tester.pump();
    expect(auth.googleCalls, 1);
    final button = find.ancestor(of: google, matching: find.byType(OutlinedButton));
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.byIcon(Icons.apple), findsNothing);
  });

  testWidgets('password recovery acknowledgement does not expose an email or claim delivery', (tester) async {
    _compact(tester);
    final auth = _Auth();
    await tester.pumpWidget(_app(const LoginScreen(), auth));
    final forgot = find.text('Mot de passe oublié ?');
    await tester.ensureVisible(forgot);
    await tester.tap(forgot);
    await tester.pumpAndSettle();
    final field = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
    await tester.enterText(field, 'synthetic@example.invalid');
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(auth.resetAddress, 'synthetic@example.invalid');
    expect(find.text('Si un compte correspond à cette adresse, un lien de réinitialisation sera envoyé.'), findsOneWidget);
  });

  testWidgets('register form remains usable at 320dp and large system text', (tester) async {
    _compact(tester);
    await tester.pumpWidget(_app(const RegisterScreen(), _Auth()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text("S'inscrire"), 180, scrollable: find.byType(Scrollable).first);
    expect(find.text("S'inscrire"), findsOneWidget);
  });
}
