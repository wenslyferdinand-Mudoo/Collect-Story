import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/router/app_router.dart';
import '../core/services/connectivity_service.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_provider.dart';
import '../core/widgets/gamification_listener.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import 'providers/collection_provider.dart';

class CollectStoryApp extends ConsumerStatefulWidget {
  const CollectStoryApp({super.key});

  @override
  ConsumerState<CollectStoryApp> createState() => _CollectStoryAppState();
}

class _CollectStoryAppState extends ConsumerState<CollectStoryApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          didChangeAppLifecycleState(
            WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
          );
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    ref.read(collectionForegroundProvider.notifier).state = foreground;
    ref.read(authProvider.notifier).setAppForeground(foreground);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    // Guard against stream errors: default to online during loading/error
    final isOnline = ref.watch(isOnlineProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Collect Story',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final palette = context.palette;
        final overlay = palette.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: palette.bottomBar,
          ),
          child: Scaffold(
            backgroundColor: palette.background,
            body: Column(
              children: [
                AnimatedSize(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  child: isOnline
                      ? const SizedBox.shrink()
                      : ColoredBox(
                          color: palette.error,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Center(
                              child: Text(
                                'Connexion réseau indisponible',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                Expanded(
                  child: GamificationListener(
                    child: child ?? const SizedBox(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
