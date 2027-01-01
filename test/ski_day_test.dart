import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/dashboard/ride_preset.dart';
import 'package:sports_scope_companion/ride/ski_day.dart';

void main() {
  test('lit le message du site, attentes absentes comprises', () {
    final day = SkiDay.fromJson({
      'type': 'ski_day',
      'runs': 3,
      'drop': 900,
      'waitLast': null,
      'waitTotal': 0,
      'waitAvg': null,
      'pistes': {'blue': 600, 'off': 300},
    })!;

    expect(day.runs, 3);
    expect(day.waitLastS, isNull);
    expect(day.pistes, {'blue': 600, 'off': 300});
    expect(SkiDay.fromJson({'runs': 'x'}), isNull);
  });

  test('le profil intégré ne demande pas la trace de ski', () {
    expect(RidePreset.builtIn.usesSkiDay, isFalse);
  });
}
