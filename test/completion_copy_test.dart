import 'package:flutter_test/flutter_test.dart';
import 'package:ryda/widgets/ui.dart';
import 'package:flutter/material.dart';

/// Two bugs that both shipped invisibly, because neither throws.
void main() {
  group('illustrations keep their artwork visible', () {
    test('a translucent backdrop stays translucent', () {
      // The completion screen passes success-at-12%. Dropping the alpha
      // made it SOLID, in the same colour as the tick drawn on top, so
      // riders saw a plain green disc instead of a checkmark.
      const accent = Color(0xFF0E8F5A);
      final faint = accent.withValues(alpha: .12);
      final svg = RIllustration.delivered(accent, faint);

      expect(svg.contains('fill-opacity'), isTrue,
          reason: 'alpha must survive into the SVG');
      final match =
          RegExp(r'fill-opacity="([\d.]+)"').firstMatch(svg);
      expect(match, isNotNull);
      expect(double.parse(match!.group(1)!), closeTo(0.12, 0.01));
    });

    test('the tick is a different colour from its backdrop', () {
      const accent = Color(0xFF0E8F5A);
      final svg =
          RIllustration.delivered(accent, accent.withValues(alpha: .12));
      // Same hex is fine ONLY because the backdrop is now transparent.
      expect(svg.contains('stroke="#0e8f5a"'), isTrue);
      expect(svg.contains('fill-opacity="0.120"'), isTrue);
    });

    test('a fully opaque colour is not made see-through', () {
      const solid = Color(0xFFFF8A00);
      final svg = RIllustration.delivered(solid, solid);
      expect(svg.contains('fill-opacity="1.000"'), isTrue);
    });
  });
}
