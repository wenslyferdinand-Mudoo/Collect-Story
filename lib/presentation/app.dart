import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/router/app_router.dart';
import '../core/services/connectivity_service.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_provider.dart';
import '../core/widgets/gamification_listener.dart';

class CollectStoryApp extends ConsumerWidget {
  const CollectStoryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: isOnline ? 0 : 28,
                color: palette.error,
                child: isOnline
                    ? const SizedBox.shrink()
                    : const Center(
                        child: Text(
                          'Pas de connexion internet',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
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
