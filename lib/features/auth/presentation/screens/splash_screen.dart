import 'dart:async';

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

  Timer? _minimumTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_minimumTimer != null || _minDurationElapsed) return;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 900);
    _minimumTimer = Timer(duration, () {
      if (mounted) {
        setState(() => _minDurationElapsed = true);
        _signalIfReady();
      }
    });
  }

  @override
  void dispose() {
    _minimumTimer?.cancel();
    super.dispose();
  }

  void _onAnimationComplete() {
    setState(() => _animationComplete = true);
    _signalIfReady();
  }

  void _signalIfReady() {
    if (mounted && _animationComplete && _minDurationElapsed &&
        !ref.read(splashCompletedProvider)) {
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
          duration: const Duration(milliseconds: 700),
          onAnimationComplete: _onAnimationComplete,
          color: Colors.white,
        ),
      ),
    );
  }
}
