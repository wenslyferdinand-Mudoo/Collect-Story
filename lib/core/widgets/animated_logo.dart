import 'package:flutter/material.dart';

import 'collect_story_brand_mark.dart';

/// Logo animé avec effet fade-in premium
/// Utilisé pour: splash transition, branding screens, loading states
class AnimatedLogo extends StatefulWidget {
  const AnimatedLogo({
    super.key,
    this.size = 120,
    this.duration = const Duration(milliseconds: 1500),
    this.onAnimationComplete,
    this.glow = true,
    this.color,
  });
  final double size;
  final Duration duration;
  final VoidCallback? onAnimationComplete;
  final bool glow;
  final Color? color;

  @override
  State<AnimatedLogo> createState() => _AnimatedLogoState();
}

class _AnimatedLogoState extends State<AnimatedLogo>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: widget.duration,
      vsync: this,
    );

    // Fade in doux (0 → 1)
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
    );

    // Scale subtil (0.8 → 1.0)
    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    // Glow pulse (optionnel)
    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 1.0, curve: Curves.easeInOut),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onAnimationComplete?.call();
      }
    });

  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      if (MediaQuery.disableAnimationsOf(context) && _controller.isAnimating) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.value = 1;
        });
      }
      return;
    }
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.value = 1;
      });
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final logoColor = widget.color ?? (isDark ? Colors.white : Colors.black);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _fadeAnimation.value,
          child: Transform.scale(
            scale: _scaleAnimation.value,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: widget.glow
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: logoColor.withValues(
                            alpha: 0.1 * _glowAnimation.value,
                          ),
                          blurRadius: 40 * _glowAnimation.value,
                          spreadRadius: 10 * _glowAnimation.value,
                        ),
                      ],
                    )
                  : null,
              child: CollectStoryBrandMark(size: widget.size),
            ),
          ),
        );
      },
    );
  }
}

/// Écran de transition avec logo animé (entre splash natif et home)
class AnimatedSplashScreen extends StatefulWidget {
  const AnimatedSplashScreen({
    super.key,
    required this.nextScreen,
    this.minimumDuration = const Duration(seconds: 2),
  });
  final Widget nextScreen;
  final Duration minimumDuration;

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen> {
  bool _animationComplete = false;
  bool _minDurationElapsed = false;

  @override
  void initState() {
    super.initState();
    // Minimum display time
    Future.delayed(widget.minimumDuration, () {
      if (mounted) {
        setState(() => _minDurationElapsed = true);
        _navigateIfReady();
      }
    });
  }

  void _onAnimationComplete() {
    setState(() => _animationComplete = true);
    _navigateIfReady();
  }

  void _navigateIfReady() {
    if (_animationComplete && _minDurationElapsed) {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => widget.nextScreen,
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 800),
        ),
      );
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
