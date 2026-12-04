import 'package:flutter_blue_plus/flutter_blue_plus.dart' show Guid;

import '../sensor_profile.dart';

/// Ce que le relais sait rediffuser : les trois services qu'une montre ou un
/// compteur sait lire. Le Di2, le radar et la batterie n'y sont pas — aucun
/// récepteur de poignet n'en fait rien, et les rediffuser ferait de l'appli un
/// faux Shimano.
const relayableKinds = [
  SensorKind.heartRate,
  SensorKind.power,
  SensorKind.speedCadence,
];

/// La capacité que porte cette caractéristique, si le relais sait la rediffuser.
SensorKind? relayKindOf(String characteristicUuid) {
  for (final profile in sensorProfiles) {
    if (!relayableKinds.contains(profile.kind)) continue;
    if (profile.characteristic == Guid(characteristicUuid)) return profile.kind;
  }
  return null;
}

/// Qui a la parole, caractéristique par caractéristique, dans le flux rediffusé.
///
/// Une caractéristique de mesure est un **flux cumulatif** (tours de manivelle,
/// tours de roue) : tricoter deux capteurs dedans donne au récepteur des deltas
/// absurdes. Une source garde donc la main, et ne la cède qu'à un capteur mieux
/// classé ou après [silence] sans trame. Pur : l'horodatage vient de la trame.
class RelayGate {
  RelayGate({
    this.silence = const Duration(seconds: 5),
    int Function(String source)? rankOf,
  }) : _rankOf = rankOf ?? ((_) => 0);

  final Duration silence;

  /// Le classement du cycliste, pour que la montre lise le même capteur que
  /// l'écran.
  final int Function(String source) _rankOf;

  final _owner = <SensorKind, ({String source, DateTime at})>{};

  bool accept(SensorKind kind, String? source, DateTime at) {
    final src = source ?? '';
    final current = _owner[kind];
    if (current == null ||
        current.source == src ||
        _rankOf(src) < _rankOf(current.source) ||
        at.difference(current.at) > silence) {
      _owner[kind] = (source: src, at: at);
      return true;
    }
    return false;
  }

  void reset() => _owner.clear();
}
