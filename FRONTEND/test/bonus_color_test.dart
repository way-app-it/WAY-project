import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way/theme/way_colors.dart';
import 'package:way/widgets/rust_bonus_card.dart';

void main() {
  const c = WayColors.dark;

  int hex(Color x) => x.toARGB32() & 0xFFFFFF;

  test('scala colore del bonus: neon fino a +5%, lilla da +50%', () {
    expect(hex(bonusColor(c, 0)), hex(c.accent));
    expect(hex(bonusColor(c, 0.05)), hex(c.accent));
    expect(hex(bonusColor(c, 0.5)), hex(c.media));
    expect(hex(bonusColor(c, 0.9)), hex(c.media));
  });

  test('a +15% il colore e\' gia\' visibilmente diverso dal neon', () {
    final x = bonusColor(c, 0.15);
    // Il blu, assente nel neon, sale in modo netto gia' al primo terzo.
    expect((x.b * 255).round(), greaterThan(80));
    expect(hex(x), isNot(hex(c.accent)));
  });

  test('ogni 5% di bonus cambia colore in modo visibile', () {
    double dist(Color a, Color b) {
      final dr = (a.r - b.r) * 255, dg = (a.g - b.g) * 255, db = (a.b - b.b) * 255;
      return dr * dr + dg * dg + db * db;
    }

    for (var b = 0.05; b < 0.45; b += 0.05) {
      final d = dist(bonusColor(c, b), bonusColor(c, b + 0.05));
      // Almeno ~17 livelli sRGB di distanza fra due tappe consecutive.
      expect(d, greaterThan(300), reason: 'da ${b * 100}% a ${(b + 0.05) * 100}%');
    }
  });

  test('a meta\' scala il colore e\' saturo, non grigio', () {
    for (final b in [0.1, 0.15, 0.2, 0.25, 0.3]) {
      final x = bonusColor(c, b);
      final hi = [x.r, x.g, x.b].reduce((a, b) => a > b ? a : b);
      final lo = [x.r, x.g, x.b].reduce((a, b) => a < b ? a : b);
      expect(hi - lo, greaterThan(0.3), reason: '+${b * 100}%');
    }
  });
}
