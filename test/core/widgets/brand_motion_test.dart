import 'dart:ui' as ui;

import 'package:collect_story/core/router/router_providers.dart';
import 'package:collect_story/core/widgets/animated_logo.dart';
import 'package:collect_story/core/widgets/collect_story_brand_mark.dart';
import 'package:collect_story/features/auth/presentation/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _reduced(Widget child) => MaterialApp(
      builder: (context, content) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: content!,
      ),
      home: Scaffold(backgroundColor: Colors.black, body: Center(child: child)),
    );

void main() {
  testWidgets(
      'opaque official logo retains its original pixels in reduced motion',
      (tester) async {
    var completed = 0;
    await tester.pumpWidget(
      _reduced(
        AnimatedLogo(
          size: 100,
          duration: const Duration(seconds: 5),
          color: Colors.white,
          onAnimationComplete: () => completed++,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image is ResizeImage
        ? (image.image as ResizeImage).imageProvider
        : image.image;
    expect((provider as AssetImage).assetName,
        'assets/logo/collect_story_logo_bw.png',);
    expect(image.color, isNull);
    expect(completed, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rendered brand has both dark badge and white artwork pixels',
      (tester) async {
    const key = ValueKey('brand-proof');
    await tester.pumpWidget(
      _reduced(
        const RepaintBoundary(
          key: key,
          child: ColoredBox(
              color: Colors.black, child: CollectStoryBrandMark(size: 100),),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image = tester.widget<Image>(find.byType(Image));
      await precacheImage(image.image, tester.element(find.byType(Image)));
    });
    await tester.pumpAndSettle();
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final data = await image.toByteData();
      image.dispose();
      return data!;
    });
    expect(bytes, isNotNull);
    var bright = 0;
    var dark = 0;
    for (var i = 0; i < bytes!.lengthInBytes; i += 4) {
      if (bytes.getUint8(i) > 230 && bytes.getUint8(i + 1) > 230) bright++;
      if (bytes.getUint8(i) < 20 && bytes.getUint8(i + 1) < 20) dark++;
    }
    expect(bright, greaterThan(1000));
    expect(dark, greaterThan(4000));
  });

  testWidgets(
      'reduced motion splash completes promptly without losing auth routing gate',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: _reduced(const SplashScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(splashCompletedProvider), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
