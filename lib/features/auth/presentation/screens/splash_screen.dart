import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/router/router_providers.dart';
import '../../../../core/widgets/animated_logo.dart';

/// Splash Screen Premium — Noir & Blanc
///
/// Design cinématique comme Netflix/Apple:
/// - Fond noir profond
/// - Logo blanc avec glow subtil
/// - Animation fade-in + scale élégante
/// - Transition fluide vers la home
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _animationComplete = false;
  bool _minDurationElapsed = false;

  @override
  void initState() {
    super.initState();
    // Minimum display time pour le branding
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) {
        setState(() => _minDurationElapsed = true);
        _signalIfReady();
      }
    });
  }

  void _onAnimationComplete() {
    setState(() => _animationComplete = true);
    _signalIfReady();
  }

  void _signalIfReady() {
    if (_animationComplete && _minDurationElapsed) {
      ref.read(splashCompletedProvider.notifier).state = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: AnimatedLogo(
          size: 140,
          duration: const Duration(milliseconds: 1800),
          onAnimationComplete: _onAnimationComplete,
          color: Colors.white,
        ),
      ),
    );
  }
}
