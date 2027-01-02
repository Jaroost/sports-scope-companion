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

  test('lit la vitesse, le cardio et la pause des descentes', () {
    final day = SkiDay.fromJson({
      'runs': 2,
      'drop': 600,
      'waitTotal': 0,
      'speedAvgLast': 10,
      'speedMaxLast': 17.5,
      'hrAvgLast': 138,
      'hrMaxLast': null,
      'pauseLast': 45,
      'speedAvg': 9.5,
      'speedMax': 20.1,
      'hrAvg': 134,
      'hrMax': 176,
    })!;

    expect(day.speedAvgLastMps, 10.0);
    expect(day.speedMaxLastMps, 17.5);
    expect(day.hrAvgLast, 138);
    expect(day.hrMaxLast, isNull);
    expect(day.pauseLastS, 45);
    expect(day.speedAvgMps, 9.5);
    expect(day.speedMaxMps, 20.1);
    expect(day.hrAvg, 134);
    expect(day.hrMax, 176);
  });

  test('le profil intégré ne demande pas la trace de ski', () {
    expect(RidePreset.builtIn.usesSkiDay, isFalse);
  });
}
