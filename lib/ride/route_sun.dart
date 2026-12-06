import 'package:flutter/foundation.dart';

/// L'exposition d'un point du tracé au soleil, telle que la page de navigation
/// la calcule (`sunExposure.ts`) : au soleil, sous les arbres, à l'ombre du
/// relief, de nuit — ou inconnue (tuiles de relief manquantes).
///
/// Les clés sont celles du site (`SunState`), recopiées à la main.
enum SunExposure {
  sun('sun'),
  forest('forest'),
  shade('shade'),
  night('night'),
  unknown('unknown');

  const SunExposure(this.key);
  final String key;

  static SunExposure fromKey(Object? key) {
    for (final value in values) {
      if (value.key == key) return value;
    }
    return SunExposure.unknown;
  }
}

/// Un tronçon d'exposition : à partir de [startM] (distance depuis le départ
/// du tracé), et jusqu'au tronçon suivant.
@immutable
class SunRun {
  const SunRun(this.startM, this.exposure);

  final double startM;
  final SunExposure exposure;
}

/// Les prochains kilomètres d'un tracé, découpés par exposition, reçus de la
/// page (message `sun_ahead`).
///
/// Le calcul est fait **une fois par fenêtre** côté site (relief et forêts :
/// rien que le téléphone sache faire hors réseau), à l'heure où l'on y passera
/// à l'allure du moment. Il se périme : [computedAt] dit quand, pour que la
/// carte n'affiche pas une ombre calculée il y a des heures.
@immutable
class RouteSunAhead {
  const RouteSunAhead({
    required this.totalM,
    required this.fromM,
    required this.toM,
    required this.runs,
    required this.computedAt,
  });

  /// Longueur du tracé entier — avec `NavState.remainingM`, de quoi situer la
  /// position sans un second message (même déduction que `_routeDistanceRange`).
  final double totalM;

  /// La fenêtre calculée, en mètres depuis le départ du tracé.
  final double fromM;
  final double toM;

  /// Triés par [SunRun.startM] ; le dernier court jusqu'à [toM].
  final List<SunRun> runs;

  final DateTime computedAt;

  static RouteSunAhead? fromJson(Map<dynamic, dynamic> json) {
    if (json['type'] != 'sun_ahead') return null;
    final totalM = json['totalM'];
    final fromM = json['fromM'];
    final toM = json['toM'];
    final raw = json['runs'];
    if (totalM is! num || fromM is! num || toM is! num || raw is! List) return null;
    final runs = <SunRun>[];
    for (final entry in raw) {
      if (entry is! List || entry.length < 2 || entry[0] is! num) continue;
      runs.add(SunRun((entry[0] as num).toDouble(), SunExposure.fromKey(entry[1])));
    }
    runs.sort((a, b) => a.startM.compareTo(b.startM));
    return RouteSunAhead(
      totalM: totalM.toDouble(),
      fromM: fromM.toDouble(),
      toM: toM.toDouble(),
      runs: runs,
      computedAt: DateTime.now(),
    );
  }

  /// Les tronçons entre [hereM] et `hereM + lengthM` (borné à la fenêtre
  /// calculée), chacun avec sa longueur — vide si [hereM] sort de la fenêtre.
  List<(SunExposure, double)> window(double hereM, double lengthM) {
    final start = hereM < fromM ? fromM : hereM;
    final end = (hereM + lengthM) < toM ? hereM + lengthM : toM;
    if (runs.isEmpty || end <= start || hereM > toM) return const [];

    final out = <(SunExposure, double)>[];
    for (var i = 0; i < runs.length; i++) {
      final runStart = runs[i].startM;
      final runEnd = i + 1 < runs.length ? runs[i + 1].startM : toM;
      final a = runStart > start ? runStart : start;
      final b = runEnd < end ? runEnd : end;
      if (b <= a) continue;
      if (out.isNotEmpty && out.last.$1 == runs[i].exposure) {
        out[out.length - 1] = (out.last.$1, out.last.$2 + (b - a));
      } else {
        out.add((runs[i].exposure, b - a));
      }
    }
    return out;
  }
}

class RouteSunNotifier extends ValueNotifier<RouteSunAhead?> {
  RouteSunNotifier() : super(null);

  /// Range un message `sun_ahead`. Illisible : ignoré (on garde le dernier
  /// calcul). Un `runs: []` explicite — tracé retiré, calcul impossible —
  /// efface : mieux vaut « pas de donnée » qu'une ombre d'un autre tracé.
  void accept(Map<dynamic, dynamic> json) {
    final next = RouteSunAhead.fromJson(json);
    if (next == null) return;
    value = next.runs.isEmpty ? null : next;
  }
}
