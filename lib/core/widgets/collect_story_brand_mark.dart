import 'package:flutter/material.dart';

/// Displays the existing opaque Collect Story logo without recolouring it.
/// The generous white margins of the supplied artwork are cropped by layout,
/// leaving the original black badge and white glyphs intact.
class CollectStoryBrandMark extends StatelessWidget {
  const CollectStoryBrandMark({super.key, this.size = 80});

  final double size;

  @override
  Widget build(BuildContext context) {
    const cropScale = 1.42;
    final decodeWidth =
        (size * cropScale * MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(32, 1254);
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * .28),
        child: Transform.scale(
          scale: cropScale,
          child: Image.asset(
            'assets/logo/collect_story_logo_bw.png',
            fit: BoxFit.contain,
            cacheWidth: decodeWidth,
            semanticLabel: 'Collect Story',
          ),
        ),
      ),
    );
  }
}
