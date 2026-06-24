import 'package:flutter/material.dart';
import '../services/pdf_watermark_service.dart';
import 'animated_logo.dart';

/// Exemples d'utilisation du branding Collect Story
/// 
/// 1. Splash animé (déjà intégré dans splash_screen.dart)
/// 2. Watermark overlay pour préviews
/// 3. Watermark pour exports PDF
class BrandingExamples extends StatelessWidget {
  const BrandingExamples({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Branding Examples'),
        backgroundColor: Colors.black,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // ─────────────────────────────────────────────────────────────
          // 1. LOGO ANIMÉ (fade-in + glow)
          // ─────────────────────────────────────────────────────────────
          _Section(
            title: '1. Logo Animé Premium',
            subtitle: 'Fade-in + scale + glow subtil',
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(
                child: AnimatedLogo(
                  size: 100,
                  color: Colors.white,
                ),
              ),
            ),
          ),

          const SizedBox(height: 32),

          // ─────────────────────────────────────────────────────────────
          // 2. WATERMARK OVERLAY (pour préviews UI)
          // ─────────────────────────────────────────────────────────────
          _Section(
            title: '2. Watermark Overlay',
            subtitle: 'Pour préviews de contenu, screenshots',
            child: PdfWatermarkService.buildWatermarkOverlay(
              config: const WatermarkConfig(
                opacity: 0.06,
                size: 80,
                position: WatermarkPosition.tiled,
                spacing: 120,
                angle: -45,
              ),
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.grey[900]!,
                      Colors.grey[850]!,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.movie_outlined,
                        size: 48,
                        color: Colors.white70,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Collection Preview',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 32),

          // ─────────────────────────────────────────────────────────────
          // 3. LOGIN BRANDING (monochrome)
          // ─────────────────────────────────────────────────────────────
          _Section(
            title: '3. Login Branding',
            subtitle: 'Version monochrome pour écrans auth',
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(
                child: AnimatedLogo(
                  size: 80,
                  duration: Duration(milliseconds: 1200),
                  glow: false,
                  color: Colors.black,
                ),
              ),
            ),
          ),

          const SizedBox(height: 32),

          // ─────────────────────────────────────────────────────────────
          // 4. DARK MODE PREMIUM
          // ─────────────────────────────────────────────────────────────
          _Section(
            title: '4. Dark Mode Premium',
            subtitle: 'Navbar, drawer, profil premium',
            child: Container(
              height: 200,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF1A1A2E),
                    Color(0xFF16213E),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(
                child: AnimatedLogo(
                  size: 90,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {

  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            color: Colors.grey[400],
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}
