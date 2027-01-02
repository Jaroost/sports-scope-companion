import 'package:flutter/foundation.dart';

/// Ce que la page de navigation calcule pour la montagne (`companionMountain.ts`) :
/// pente sous les skis, bulletin d'avalanche et piste en cours. Chaque message est daté à
/// sa réception : sans réseau la page n'envoie plus rien, et l'ancien chiffre doit
/// s'effacer plutôt que de passer pour celui d'ici.
double? _num(Object? raw) => raw is num ? raw.toDouble() : null;

/// Les huit secteurs, dans les abréviations du SLF (anglaises).
const _aspects = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

String aspectOf(double degrees) => _aspects[((degrees % 360) / 45).round() % 8];

/// Les mêmes secteurs tels qu'on les écrit en français.
String aspectLabel(String aspect) => aspect.replaceAll('W', 'O');

@immutable
class TerrainSlope {
  const TerrainSlope({required this.slopeDeg, required this.aspectDeg, required this.altitudeM, required this.at});

  final int slopeDeg;

  /// Vers où la pente descend, 0 = nord.
  final double aspectDeg;
  final int altitudeM;
  final DateTime at;

  static const ttl = Duration(seconds: 30);

  bool isStale(DateTime now) => now.difference(at) > ttl;

  static TerrainSlope? fromJson(Map<dynamic, dynamic> json, DateTime at) {
    final slope = _num(json['slopeDeg']);
    final aspect = _num(json['aspectDeg']);
    final altitude = _num(json['altitudeM']);
    if (slope == null || aspect == null || altitude == null) return null;
    return TerrainSlope(slopeDeg: slope.round(), aspectDeg: aspect, altitudeM: altitude.round(), at: at);
  }
}

@immutable
class AvalancheProblem {
  const AvalancheProblem({required this.aspects, this.aboveM, this.belowM});

  final List<String> aspects;
  final int? aboveM;
  final int? belowM;

  bool coversAltitude(int altitudeM) =>
      (aboveM == null || altitudeM >= aboveM!) && (belowM == null || altitudeM <= belowM!);
}

@immutable
class Avalanche {
  const Avalanche({required this.covered, this.level, this.subdivision, this.region, this.validUntil, this.problems = const []});

  /// Faux hors Suisse ou sans bulletin en vigueur.
  final bool covered;

  /// 1 (faible) à 5 (très fort).
  final int? level;
  final String? subdivision;
  final String? region;
  final DateTime? validUntil;
  final List<AvalancheProblem> problems;

  bool isExpired(DateTime now) => validUntil != null && now.isAfter(validUntil!);

  static Avalanche? fromJson(Map<dynamic, dynamic> json) {
    if (json['covered'] != true) return json['covered'] == false ? const Avalanche(covered: false) : null;
    final level = _num(json['level'])?.round();
    if (level == null || level < 1 || level > 5) return null;
    final problems = json['problems'];
    return Avalanche(
      covered: true,
      level: level,
      subdivision: json['subdivision'] is String ? json['subdivision'] as String : null,
      region: json['region'] is String ? json['region'] as String : null,
      validUntil: json['validUntil'] is String ? DateTime.tryParse(json['validUntil'] as String) : null,
      problems: [
        if (problems is List)
          for (final entry in problems)
            if (entry is Map)
              AvalancheProblem(
                aspects: [
                  if (entry['aspects'] is List)
                    for (final a in entry['aspects'] as List) '$a',
                ],
                aboveM: _num(entry['above'])?.round(),
                belowM: _num(entry['below'])?.round(),
              ),
      ],
    );
  }
}

@immutable
class SkiPisteNow {
  const SkiPisteNow({required this.onPiste, required this.at, this.name, this.difficulty, this.distM, this.dropM});

  final bool onPiste;
  final DateTime at;

  /// Nom, à défaut numéro.
  final String? name;
  final String? difficulty;
  final int? distM;
  final int? dropM;

  static const ttl = Duration(seconds: 30);

  bool isStale(DateTime now) => now.difference(at) > ttl;

  static SkiPisteNow? fromJson(Map<dynamic, dynamic> json, DateTime at) {
    final onPiste = json['onPiste'];
    if (onPiste is! bool) return null;
    return SkiPisteNow(
      onPiste: onPiste,
      at: at,
      name: (json['name'] ?? json['ref']) as String?,
      difficulty: json['difficulty'] is String ? json['difficulty'] as String : null,
      distM: _num(json['distM'])?.round(),
      dropM: _num(json['dropM'])?.round(),
    );
  }
}
