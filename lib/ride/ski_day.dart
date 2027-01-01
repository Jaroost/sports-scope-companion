import 'package:flutter/foundation.dart';

import '../recording/ride_store.dart';
import '../recording/track_point.dart';

/// La journée de ski en cours, telle que le site l'a analysée (message `ski_day`) : le
/// téléphone pousse sa trace à la page de navigation, le serveur la découpe en descentes et
/// remontées (`SkiAnalysis`, la même analyse qu'après la sortie). Sans réseau, le dernier
/// résultat reste affiché.
@immutable
class SkiDay {
  const SkiDay({
    required this.runs,
    required this.dropM,
    required this.waitLastS,
    required this.waitTotalS,
    required this.waitAvgS,
    required this.pistes,
  });

  final int runs;
  final int dropM;

  /// Nuls tant qu'aucune remontée n'a été détectée.
  final int? waitLastS;
  final int waitTotalS;
  final int? waitAvgS;

  /// D− par couleur : `green`, `blue`, `red`, `black`, `yellow`, `off` (hors piste).
  final Map<String, int> pistes;

  static SkiDay? fromJson(Map<dynamic, dynamic> json) {
    final runs = json['runs'];
    final drop = json['drop'];
    final total = json['waitTotal'];
    if (runs is! num || drop is! num || total is! num) return null;
    final pistes = json['pistes'];
    return SkiDay(
      runs: runs.toInt(),
      dropM: drop.round(),
      waitLastS: (json['waitLast'] as num?)?.round(),
      waitTotalS: total.round(),
      waitAvgS: (json['waitAvg'] as num?)?.round(),
      pistes: {
        if (pistes is Map)
          for (final entry in pistes.entries)
            if (entry.value is num) '${entry.key}': (entry.value as num).round(),
      },
    );
  }
}

class SkiDayNotifier extends ValueNotifier<SkiDay?> {
  SkiDayNotifier() : super(null);

  void accept(Map<dynamic, dynamic> json) {
    final next = SkiDay.fromJson(json);
    if (next != null) value = next;
  }
}

/// Ce qu'il reste à pousser à la page : les points écrits depuis le dernier passage.
class SkiTrackFeed {
  SkiTrackFeed(this.store);

  final RideStore store;

  /// Un point toutes les [_stepS] secondes suffit à l'analyse, et divise l'envoi d'autant.
  static const _stepS = 2;

  String? _rideId;
  int _offset = 0;
  int _lastAt = 0;
  bool _reset = true;

  /// La page a été rechargée : elle a tout oublié, on repart du début.
  void restart() {
    _offset = 0;
    _lastAt = 0;
    _reset = true;
  }

  /// `[epoch, lat, lng, altitude, distance, vitesse]`, et s'il faut repartir de zéro.
  Future<({List<List<num?>> rows, bool reset})> next(String rideId) async {
    if (rideId != _rideId) {
      _rideId = rideId;
      restart();
    }
    final read = await store.pointsAfter(rideId, _offset, max: 100000);
    _offset = read.offset;
    final reset = _reset;
    _reset = false;
    return (rows: rowsOf(read.points), reset: reset);
  }

  @visibleForTesting
  List<List<num?>> rowsOf(List<TrackPoint> points) {
    final rows = <List<num?>>[];
    for (final point in points) {
      final at = point.at.millisecondsSinceEpoch ~/ 1000;
      if (at - _lastAt < _stepS) continue;
      _lastAt = at;
      rows.add([
        at,
        point.lat,
        point.lng,
        point.baroAltitudeM ?? point.altitudeM,
        point.distanceM.round(),
        point.speedMps,
      ]);
    }
    return rows;
  }
}
