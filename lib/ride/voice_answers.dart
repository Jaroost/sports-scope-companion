import '../recording/ride_stats.dart';
import '../training_program/training_program.dart';
import 'battery_status.dart';
import 'nav_state.dart';
import 'route_climbs.dart';

// Les réponses des questions vocales, mises en phrases. Pures : la coquille
// leur passe ce qu'elle sait, elles rendent ce qu'on entendra. Écrites pour
// l'oreille et non pour l'œil — pas d'unité abrégée (« km » se lit mal selon
// le moteur), pas de décimale là où elle ne change pas la décision, et la
// mesure absente **tue** plutôt que dite « zéro » : même règle que le `—` de
// l'écran.

/// « 850 mètres », « 4,2 kilomètres », « 37 kilomètres ». Une décimale sous
/// 10 km seulement : au-delà, la centaine de mètres n'apprend plus rien.
String spokenDistanceM(double meters) {
  if (meters < 1000) return '${(meters / 10).round() * 10} mètres';
  final km = meters / 1000;
  if (km < 10) {
    final text = km.toStringAsFixed(1).replaceAll('.', ',');
    return '${text.endsWith(',0') ? text.substring(0, text.length - 2) : text} kilomètres';
  }
  return '${km.round()} kilomètres';
}

/// « 45 secondes », « 3 minutes 20 », « 1 heure 12 ».
String spokenDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  if (h > 0) return '$h heure${h > 1 ? 's' : ''}${m > 0 ? ' $m' : ''}';
  if (m > 0) return '$m minute${m > 1 ? 's' : ''}${s > 0 ? ' $s' : ''}';
  return '$s seconde${s > 1 ? 's' : ''}';
}

/// Ce qui reste du tracé. `null` si la page ne dit rien d'exploitable : pas de
/// tracé suivi, ou un état périmé — on ne lit pas un chiffre d'il y a une
/// minute comme s'il était frais.
String? spokenRemaining(NavState? nav, DateTime now) {
  if (nav == null || !nav.onRoute || nav.isStale(now)) return null;
  if (nav.arrived) return 'Vous êtes arrivé.';
  final gain = nav.remainingGainM.round();
  return 'Il reste ${spokenDistanceM(nav.remainingM)}'
      '${gain > 0 ? ' et $gain mètres de dénivelé' : ', sans dénivelé'}.';
}

/// Le bilan de la sortie enregistrée. [gpsEnabled] faux (home-trainer) : ni
/// distance ni vitesse, qui ne veulent rien dire sur un rouleau.
String spokenAverages({
  required RideStats stats,
  required double distanceM,
  required Duration recorded,
  required bool gpsEnabled,
}) {
  final parts = <String>[];
  if (gpsEnabled && distanceM > 0) {
    parts.add('${spokenDistanceM(distanceM)} en ${spokenDuration(recorded)}');
  } else {
    parts.add(spokenDuration(recorded));
  }
  if (gpsEnabled) {
    if (stats.avgSpeedMps case final v?) parts.add('${(v * 3.6).round()} kilomètres heure de moyenne');
    final ascent = stats.ascentM.round();
    if (ascent > 0) parts.add('$ascent mètres de dénivelé');
  }
  if (stats.avgPower case final w?) {
    final np = stats.normalizedPowerW;
    parts.add('puissance moyenne $w watts${np != null && np > w ? ', normalisée $np' : ''}');
  }
  if (stats.avgHeartRate case final hr?) parts.add('cardio moyen $hr');
  if (stats.avgCadence case final c?) parts.add('cadence moyenne $c');
  return '${parts.join('. ')}.';
}

/// Les batteries, les plus basses d'abord : c'est la seule qui compte, autant
/// ne pas attendre la fin de la liste pour l'entendre. Les appareils
/// déconnectés sont tus — leur dernier niveau se lirait comme du direct.
String spokenBatteries(List<BatteryStatus> statuses) {
  final known = [
    for (final s in statuses)
      if (s.connected && s.percent != null) s,
  ]..sort((a, b) => a.percent!.compareTo(b.percent!));
  if (known.isEmpty) return 'Aucun niveau de batterie connu.';
  return '${[
    for (final s in known) '${s.isPhone ? 'Téléphone' : s.label} ${s.percent} pour cent${s.low ? ', faible' : ''}',
  ].join('. ')}.';
}

/// Le bloc en cours : son nom, ce qu'il en reste, la cible et la consigne.
/// La consigne est le texte que le site lit déjà à l'ouverture du bloc
/// (`WorkoutMilestone.description`) — « que faire » en une phrase.
String spokenWorkoutBlock(TrainingProgram program, Duration elapsed) {
  final current = program.milestoneAt(elapsed);
  if (current == null) return 'L\'entraînement n\'a pas encore commencé.';
  final remaining = program.remainingAt(elapsed);
  final name = current.segmentName.trim();
  final parts = <String>[
    if (name.isNotEmpty) name,
    if (remaining != null)
      'encore ${spokenDuration(remaining)}'
    else
      'dernier bloc',
  ];
  final target = _spokenTarget(current);
  if (target != null) parts.add(target);
  final description = current.description.trim();
  if (description.isNotEmpty) parts.add(description);
  if (remaining != null) {
    final next = program.nextMilestoneAt(elapsed);
    final nextName = next?.segmentName.trim() ?? '';
    if (nextName.isNotEmpty) parts.add('Ensuite, $nextName');
  }
  return '${parts.join('. ')}.';
}

String? _spokenTarget(WorkoutMilestone m) {
  String? range(double? target, double? min, double? max, String unit) {
    if (min != null && max != null) return 'entre ${min.round()} et ${max.round()} $unit';
    if (target != null) return '${target.round()} $unit';
    if (min != null) return 'au moins ${min.round()} $unit';
    if (max != null) return 'au plus ${max.round()} $unit';
    return null;
  }

  final targets = [
    range(m.targetPower, m.minPower, m.maxPower, 'watts'),
    range(m.targetHeartRate, m.minHeartRate, m.maxHeartRate, 'de cardio'),
    range(m.targetCadence, m.minCadence, m.maxCadence, 'de cadence'),
    range(m.targetSpeedKmh, m.minSpeedKmh, m.maxSpeedKmh, 'kilomètres heure'),
  ].whereType<String>().toList();
  return targets.isEmpty ? null : 'Cible ${targets.join(', ')}';
}

/// Le col en cours, sinon le prochain. [traveledM] `null` (hors trace, état
/// périmé) : on nomme le col sans dire à quelle distance il est — mieux vaut
/// pas de distance qu'une fausse.
String spokenNextClimb(RouteClimbs? list, double? traveledM, NavClimb? current) {
  if (list == null) return 'Aucun col connu : pas d\'itinéraire en cours.';
  for (final climb in list.climbs) {
    final status = climbStatusOf(climb, traveledM);
    if (status == ClimbStatus.done) continue;
    final name = climb.name?.trim().isNotEmpty == true ? climb.name!.trim() : null;
    if (status == ClimbStatus.current) {
      final gain = current?.remainingGainM.round();
      final left = traveledM == null ? null : climb.endDistM - traveledM;
      final parts = [
        'Vous êtes dans ${name ?? 'un col'}',
        if (left != null) 'encore ${spokenDistanceM(left)}',
        if (gain != null && gain > 0) '$gain mètres de dénivelé',
      ];
      return '${parts.join(', ')}.';
    }
    final category = climb.category?.trim();
    final parts = [
      'Prochain col${name != null ? ', $name' : ''}',
      if (traveledM != null) 'dans ${spokenDistanceM(climb.startDistM - traveledM)}',
      '${spokenDistanceM(climb.lengthM)} à ${climb.avgGrade.toStringAsFixed(1).replaceAll('.', ',')} pour cent',
      '${climb.gainM.round()} mètres de dénivelé',
      if (category != null && category.isNotEmpty) 'catégorie $category',
    ];
    return '${parts.join(', ')}.';
  }
  return 'Plus de col sur le tracé.';
}
