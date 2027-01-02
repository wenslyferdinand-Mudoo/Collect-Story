import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the splash screen animation has finished.
/// Controlled by [SplashScreen]; consumed by the GoRouter redirect.
/// Used to gate router decisions until the splash visual completes.
final splashCompletedProvider = StateProvider<bool>((_) => false);

/// Whether the user has already seen the onboarding flow.
/// Loaded from SharedPreferences in `main.dart` and overridden in
/// `ProviderScope` so the router can read it synchronously.
final hasSeenOnboardingProvider = StateProvider<bool>((_) => false);
