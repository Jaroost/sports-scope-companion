/// Qui a la parole quand plusieurs appareils mesurent la même chose.
///
/// Le hub n'a qu'**une** valeur par mesure : une ceinture et une montre
/// connectées ensemble écrivaient à tour de rôle dans le même
/// `latestHeartRate`, et l'enregistrement tricotait les deux courbes. Le
/// cycliste classe donc ses capteurs, et le mieux classé qui parle l'emporte ;
/// les suivants ne servent que de **relève**.
///
/// La relève n'est pas un luxe : une ceinture qui glisse ou dont la pile
/// flanche se tait en pleine sortie, et une trace sans cardio ne se rattrape
/// pas. Un capteur garde la main tant qu'il a donné une mesure utile depuis
/// moins de [silence] ; au-delà, les suivants reprennent, et il la retrouve à
/// sa première mesure utile.
///
/// Une instance par mesure. Pur, sans horloge à lui : l'horodatage vient de la
/// trame.
class SourcePriorityGate {
  SourcePriorityGate({this.silence = const Duration(seconds: 5)});

  final Duration silence;

  final _liveAt = <String, DateTime>{};

  /// Faut-il retenir cette mesure venue de [source] ?
  ///
  /// [rankOf] (0 = le plus important) est relu à chaque appel plutôt que figé :
  /// le classement se change sur la page des capteurs, pendant que les trames
  /// arrivent.
  ///
  /// [live] distingue la mesure utile du remplissage : une ceinture posée sur
  /// la table peut continuer d'émettre des zéros, qui ne doivent ni tenir la
  /// place ni s'intercaler entre les mesures d'un autre.
  bool accept({
    required String source,
    required int Function(String source) rankOf,
    required DateTime at,
    required bool live,
  }) {
    if (live) _liveAt[source] = at;
    final rank = rankOf(source);
    return !_liveAt.entries.any((other) =>
        other.key != source &&
        at.difference(other.value) < silence &&
        (!live || rankOf(other.key) < rank));
  }
}
