import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Service de watermark branding pour exports PDF et partages
/// Architecture: génère un watermark subtil en overlay
class PdfWatermarkService {
  static const String _logoPath = 'assets/logo/collect_story_logo_bw.png';
  static const String _appName = 'COLLECT STORY';
  static const String _tagline = 'Le cerveau de ta vie cinématographique';

  /// Configuration du watermark
  static const WatermarkConfig defaultConfig = WatermarkConfig(
    opacity: 0.08,
    size: 60,
    position: WatermarkPosition.bottomRight,
    spacing: 150,
    angle: -45,
  );

  /// Génère un watermark subtil pour PDF export
  static Future<Uint8List?> generateWatermarkLayer({
    required Size pageSize,
    WatermarkConfig? config,
    Color? color,
  }) async {
    final watermarkConfig = config ?? defaultConfig;
    final paintColor = color ?? Colors.black;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(
        Offset.zero & pageSize,
        Paint()..color = Colors.transparent,
      );

    // Charger le logo
    final logoData = await rootBundle.load(_logoPath);
    final logoCodec =
        await ui.instantiateImageCodec(logoData.buffer.asUint8List());
    final logoFrame = await logoCodec.getNextFrame();
    final logoImage = logoFrame.image;

    // Dessiner le watermark en pattern
    final paint = Paint()
      ..colorFilter = ColorFilter.mode(
        paintColor.withValues(alpha: watermarkConfig.opacity),
        BlendMode.srcATop,
      );

    canvas
      ..save()
      ..rotate(watermarkConfig.angle * 3.14159 / 180);

    // Pattern de watermarks répétés
    for (var x = -pageSize.width;
        x < pageSize.width * 2;
        x += watermarkConfig.spacing) {
      for (var y = -pageSize.height;
          y < pageSize.height * 2;
          y += watermarkConfig.spacing) {
        canvas.drawImageRect(
          logoImage,
          Rect.fromLTWH(
              0, 0, logoImage.width.toDouble(), logoImage.height.toDouble()),
          Rect.fromCenter(
            center: Offset(x, y),
            width: watermarkConfig.size,
            height: watermarkConfig.size,
          ),
          paint,
        );
      }
    }

    canvas.restore();

    // Footer branding
    final textStyle = ui.TextStyle(
      color: paintColor.withValues(alpha: 0.2),
      fontSize: 10,
      fontWeight: ui.FontWeight.w500,
    );

    final paragraphBuilder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: ui.TextAlign.right,
        fontSize: 10,
      ),
    )
      ..pushStyle(textStyle)
      ..addText('$_appName · $_tagline · collectstory.app');

    final paragraph = paragraphBuilder.build()
      ..layout(ui.ParagraphConstraints(width: pageSize.width - 40));

    canvas.drawParagraph(
      paragraph,
      Offset(20, pageSize.height - 30),
    );

    final picture = recorder.endRecording();
    final image =
        await picture.toImage(pageSize.width.toInt(), pageSize.height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

    return byteData?.buffer.asUint8List();
  }

  /// Widget watermark pour previews UI
  static Widget buildWatermarkOverlay({
    required Widget child,
    WatermarkConfig? config,
  }) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: (config ?? defaultConfig).opacity * 2,
              child: Image.asset(
                _logoPath,
                repeat: ImageRepeat.repeat,
                color: Colors.white.withValues(alpha: 0.5),
                colorBlendMode: BlendMode.srcATop,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Configuration du watermark
class WatermarkConfig {
  // degrés

  const WatermarkConfig({
    required this.opacity,
    required this.size,
    required this.position,
    required this.spacing,
    required this.angle,
  });
  final double opacity; // 0.0 - 1.0
  final double size;
  final WatermarkPosition position;
  final double spacing;
  final double angle;
}

enum WatermarkPosition {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  center,
  tiled,
}
