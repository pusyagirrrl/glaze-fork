import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:glaze_flutter/shared/widgets/noise_overlay.dart';

void main() {
  testWidgets('bakes one shared tile for surfaces of different cell sizes', (
    tester,
  ) async {
    // A tint/alpha pair no other test uses, so the first build is a cache miss
    // and the bake is observable.
    const tint = Color(0xFF0A0B0C);
    const opacity = 0.37;
    const intensity = 0.91;

    NoiseOverlay.debugResetBakeCount();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              // Small surface: stepFor(40 * 40) == 1.
              SizedBox(
                width: 40,
                height: 40,
                child: NoiseOverlay(
                  opacity: opacity,
                  intensity: intensity,
                  tint: tint,
                ),
              ),
              // Large surface: stepFor(400 * 400) == 4.
              SizedBox(
                width: 400,
                height: 400,
                child: NoiseOverlay(
                  opacity: opacity,
                  intensity: intensity,
                  tint: tint,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // The grain does not depend on the cell size, so the second size must reuse
    // the tile the first started — one bake, not one per size.
    expect(NoiseOverlay.debugBakeCount, 1);
  });

  test('the tile is built from pixels: premultiplied grain of the tint', () {
    const tint = Color(0xFF204060);
    final pixels = NoiseOverlay.debugGrainPixels(tint, 0.5);
    expect(pixels.length, 128 * 128 * 4);
    var maxAlpha = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      final a = pixels[i + 3];
      if (a > maxAlpha) maxAlpha = a;
      // Premultiplied: no channel above alpha, each the tint scaled by it.
      expect(pixels[i], closeTo(0x20 / 255 * a, 1));
      expect(pixels[i + 1], lessThanOrEqualTo(a));
      expect(pixels[i + 2], lessThanOrEqualTo(a));
    }
    // Alpha spans the grain up to the alpha scale, not a flat fill.
    expect(maxAlpha, inInclusiveRange(120, 128));
    // The same seed every time: the grain does not change between runs.
    expect(NoiseOverlay.debugGrainPixels(tint, 0.5), pixels);
  });
}
