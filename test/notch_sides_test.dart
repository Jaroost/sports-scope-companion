import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/ride/widgets/notch_band.dart';

DisplayFeature _cutout(Rect bounds) => DisplayFeature(
      bounds: bounds,
      type: DisplayFeatureType.cutout,
      state: DisplayFeatureState.unknown,
    );

void main() {
  test('portrait : la caméra sépare les deux valeurs', () {
    final sides = notchSidesFor(
      width: 400,
      height: 60,
      features: [_cutout(const Rect.fromLTRB(180, 0, 220, 40))],
    );

    expect(sides, (start: 0.0, left: 180.0, gap: 40.0, right: 180.0));
  });

  test('paysage, caméra au milieu d\'un côté : deux moitiés égales', () {
    for (final bounds in const [
      Rect.fromLTRB(0, 180, 40, 220),
      Rect.fromLTRB(760, 180, 800, 220),
    ]) {
      final sides = notchSidesFor(width: 800, height: 60, features: [_cutout(bounds)]);

      expect(sides, (start: 0.0, left: 400.0, gap: 0.0, right: 400.0));
    }
  });

  test('caméra dans un coin de la bande : les valeurs l\'évitent', () {
    final sides = notchSidesFor(
      width: 800,
      height: 60,
      features: [_cutout(const Rect.fromLTRB(0, 10, 40, 50))],
    );

    expect(sides, (start: 40.0, left: 380.0, gap: 0.0, right: 380.0));
  });

  test('sans encoche : deux moitiés égales', () {
    final sides = notchSidesFor(width: 400, height: 60, features: const []);

    expect(sides, (start: 0.0, left: 200.0, gap: 0.0, right: 200.0));
  });
}
