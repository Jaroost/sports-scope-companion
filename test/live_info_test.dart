import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/dashboard/dashboard_block.dart';
import 'package:sports_scope_companion/recording/elevation_profile_point.dart';
import 'package:sports_scope_companion/ride/blocks/live_info_block.dart';
import 'package:sports_scope_companion/ride/mountain_data.dart';
import 'package:sports_scope_companion/ride/route_profile.dart';
import 'package:sports_scope_companion/ride/tour_day.dart';

/// Un point toutes les 10 s, altitude linéaire entre les étapes `(durée s, altitude, vitesse)`.
List<TourSample> track(List<(int, double, double)> legs, {double from = 1000}) {
  final out = [TourSample(0, from, 1)];
  var at = 0;
  var altitude = from;
  for (final (duration, to, speed) in legs) {
    for (var t = 10; t <= duration; t += 10) {
      out.add(TourSample(at + t, altitude + (to - altitude) * t / duration, speed));
    }
    at += duration;
    altitude = to;
  }
  return out;
}

void main() {
  test('compte montées, transition au sommet et pause en montée', () {
    final day = TourDay.of(track([
      (900, 1150, 1),
      (120, 1150, 0), // pause en pleine montée
      (900, 1300, 1),
      (600, 1300, 0), // sommet
      (300, 1000, 8),
      (600, 1100, 1),
    ]))!;

    expect(day.ascents, 2);
    expect(day.gainM, 400);
    expect(day.climbing, isTrue);
    expect(day.legGainM, 100);
    expect(day.vam, 600);
    expect(day.pauseS, inInclusiveRange(100, 140));
    expect(day.transitionS, inInclusiveRange(580, 620));
  });

  test('le prochain sommet du tracé s\'arrête à la première vraie descente', () {
    const profile = RouteProfile(
      totalDistM: 4000,
      points: [
        ElevationProfilePoint(distM: 0, altM: 1000),
        ElevationProfilePoint(distM: 1000, altM: 1200),
        ElevationProfilePoint(distM: 2000, altM: 1300),
        ElevationProfilePoint(distM: 3000, altM: 1100),
        ElevationProfilePoint(distM: 4000, altM: 1600),
      ],
      segmentGrades: [0, 0, 0, 0],
    );

    expect(nextSummit(profile, 900)!.gainM, 100);
    expect(timeToSummit((gainM: 300, distM: 1000), 600), const Duration(minutes: 30));
    expect(timeToSummit((gainM: 300, distM: 1000), null), const Duration(hours: 1));
  });

  test('les messages de la page', () {
    final bulletin = Avalanche.fromJson({
      'covered': true,
      'level': 3,
      'problems': [
        {'aspects': ['N', 'NE'], 'above': 2200},
      ],
    })!;
    expect(bulletin.problems.single.coversAltitude(2400), isTrue);
    expect(bulletin.problems.single.coversAltitude(2000), isFalse);
    expect(Avalanche.fromJson({'covered': false})!.covered, isFalse);
    expect(aspectOf(350), 'N');
    expect(aspectLabel(aspectOf(250)), 'O');
  });

  test('les composants et la plage visée', () {
    final block = DashboardBlock.parse({'kind': 'workout_target', 'mode': 'compact'}) as LiveInfoBlock;
    expect(block.mode, LiveInfoMode.compact);
    for (final kind in LiveInfoKind.values) {
      expect((DashboardBlock.parse({'kind': kind.key}) as LiveInfoBlock).info, kind);
    }
    expect(targetRangeLabel(230, 260, 245), '230–260');
    expect(targetRangeLabel(230, null, null), '≥ 230');
    expect(targetRangeLabel(null, null, null), isNull);
  });
}
