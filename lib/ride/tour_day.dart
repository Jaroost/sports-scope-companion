import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../recording/ride_store.dart';
import '../recording/track_point.dart';
import 'route_profile.dart';

/// La journée de ski de randonnée, calculée sur le téléphone (la montagne n'a pas de
/// réseau) avec les mêmes seuils que `TourAnalysis` côté site : un changement de sens
/// compte à partir de [_swingM] de dénivelé, un arrêt à partir de [_stopS] secondes.
@immutable
class TourDay {
  const TourDay({
    required this.ascents,
    required this.gainM,
    required this.upS,
    required this.downS,
    required this.transitionS,
    required this.pauseS,
    required this.climbing,
    required this.legGainM,
    required this.legS,
  });

  final int ascents;
  final int gainM;
  final int upS;
  final int downS;

  /// Arrêts au sommet ou en bas (peaux, fixations).
  final int transitionS;
  final int pauseS;

  /// La portion en cours monte.
  final bool climbing;

  /// D+ et durée (arrêts compris) de la montée en cours ; zéro en descente.
  final int legGainM;
  final int legS;

  /// Vitesse ascensionnelle de la montée en cours (m/h), nulle avant 5 min.
  int? get vam => climbing && legS >= 300 ? (legGainM * 3600 / legS).round() : null;

  static const _swingM = 40.0;
  static const _stopS = 45;
  static const _stoppedMps = 0.3;

  /// Marge autour d'un sommet ou d'un bas pour qu'un arrêt soit une transition.
  static const _turnS = 90;

  static TourDay? of(List<TourSample> samples) {
    if (samples.length < 2) return null;

    // Zigzag : les points de retournement, en indices.
    final turns = <int>[0];
    int? direction;
    var low = 0, high = 0, extreme = 0;
    for (var i = 1; i < samples.length; i++) {
      final alt = samples[i].altitudeM;
      if (direction == null) {
        if (alt < samples[low].altitudeM) low = i;
        if (alt > samples[high].altitudeM) high = i;
        if (alt - samples[low].altitudeM >= _swingM) {
          direction = 1;
          if (low > 0) turns.add(low);
          extreme = i;
        } else if (samples[high].altitudeM - alt >= _swingM) {
          direction = -1;
          if (high > 0) turns.add(high);
          extreme = i;
        }
        continue;
      }
      if ((alt - samples[extreme].altitudeM) * direction > 0) {
        extreme = i;
      } else if ((samples[extreme].altitudeM - alt) * direction >= _swingM) {
        turns.add(extreme);
        direction = -direction;
        extreme = i;
      }
    }

    // Arrêts assez longs, en [début, fin] de temps.
    final stops = <(int, int)>[];
    int? since;
    for (var i = 0; i < samples.length; i++) {
      final stopped = samples[i].speedMps < _stoppedMps;
      if (stopped) since ??= samples[i].epochS;
      if (since != null && (!stopped || i == samples.length - 1)) {
        if (samples[i].epochS - since >= _stopS) stops.add((since, samples[i].epochS));
        since = null;
      }
    }

    int stoppedIn(int from, int to) =>
        stops.fold(0, (sum, s) => sum + math.max(0, math.min(s.$2, to) - math.max(s.$1, from)));

    var ascents = 0, upS = 0, downS = 0;
    var gain = 0.0;
    final bounds = [...turns, samples.length - 1];
    var climbing = false;
    var legGain = 0.0;
    var legS = 0;
    for (var k = 0; k + 1 < bounds.length; k++) {
      final a = samples[bounds[k]], b = samples[bounds[k + 1]];
      final rise = b.altitudeM - a.altitudeM;
      final last = k + 2 == bounds.length;
      // Avant le premier retournement, le sens n'est pas établi.
      final up = last && direction != null ? direction > 0 : rise > 0;
      if (direction == null) continue;
      final moving = b.epochS - a.epochS - stoppedIn(a.epochS, b.epochS);
      if (up) {
        ascents++;
        upS += moving;
        gain += math.max(0, rise);
      } else {
        downS += moving;
      }
      if (last) {
        climbing = up;
        legGain = up ? math.max(0, rise) : 0;
        legS = up ? b.epochS - a.epochS : 0;
      }
    }

    var transitionS = 0, pauseS = 0;
    for (final (from, to) in stops) {
      final atTurn = turns.skip(1).any((i) => samples[i].epochS >= from - _turnS && samples[i].epochS <= to + _turnS);
      atTurn ? transitionS += to - from : pauseS += to - from;
    }

    return TourDay(
      ascents: ascents,
      gainM: gain.round(),
      upS: upS,
      downS: downS,
      transitionS: transitionS,
      pauseS: pauseS,
      climbing: climbing,
      legGainM: legGain.round(),
      legS: legS,
    );
  }
}

@immutable
class TourSample {
  const TourSample(this.epochS, this.altitudeM, this.speedMps);

  final int epochS;
  final double altitudeM;
  final double speedMps;
}

/// Ce qu'il reste à monter jusqu'au prochain sommet du tracé, à [traveledM] de son départ :
/// `null` s'il n'y a plus rien de notable devant.
({int gainM, double distM})? nextSummit(RouteProfile profile, double traveledM) {
  var gain = 0.0, peakGain = 0.0, peakDist = traveledM;
  double? peakAlt, previous;
  for (final point in profile.points) {
    if (point.distM < traveledM) continue;
    if (previous != null && point.altM > previous) gain += point.altM - previous;
    previous = point.altM;
    if (peakAlt == null || point.altM > peakAlt) {
      peakAlt = point.altM;
      peakGain = gain;
      peakDist = point.distM;
    } else if (peakAlt - point.altM >= TourDay._swingM) {
      break;
    }
  }
  if (peakGain < 10) return null;
  return (gainM: peakGain.round(), distM: peakDist - traveledM);
}

/// Temps jusqu'au sommet : à la vitesse ascensionnelle de la montée en cours, à défaut par
/// la méthode de Munter (4 km-effort par heure, comme le site).
Duration timeToSummit(({int gainM, double distM}) summit, int? vam) {
  final hours = vam != null && vam >= 100 ? summit.gainM / vam : (summit.distM / 1000 + summit.gainM / 100) / 4;
  return Duration(seconds: (hours * 3600).round());
}

/// Tient la journée à jour à partir des points enregistrés, lus au fil de l'eau.
class TourDayTracker extends ValueNotifier<TourDay?> {
  TourDayTracker(this.store) : super(null);

  final RideStore store;

  static const _stepS = 2;

  final List<TourSample> _samples = [];
  String? _rideId;
  int _offset = 0;
  bool _busy = false;

  Future<void> update(String rideId) async {
    if (_busy) return;
    _busy = true;
    try {
      if (rideId != _rideId) {
        _rideId = rideId;
        _offset = 0;
        _samples.clear();
      }
      final read = await store.pointsAfter(rideId, _offset, max: 100000);
      _offset = read.offset;
      add(read.points);
    } finally {
      _busy = false;
    }
  }

  @visibleForTesting
  void add(List<TrackPoint> points) {
    for (final point in points) {
      final altitude = point.baroAltitudeM ?? point.altitudeM;
      if (altitude == null) continue;
      final at = point.at.millisecondsSinceEpoch ~/ 1000;
      if (_samples.isNotEmpty && at - _samples.last.epochS < _stepS) continue;
      // Sans vitesse, on suppose qu'on avance : jamais d'arrêt inventé.
      _samples.add(TourSample(at, altitude, point.speedMps ?? 1));
    }
    value = TourDay.of(_samples);
  }
}
