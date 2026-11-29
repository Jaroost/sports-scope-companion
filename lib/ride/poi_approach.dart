import '../recording/gps_fix.dart';
import 'nearby_pois.dart';

/// Un POI qui vient d'entrer dans le rayon, avec sa distance au moment du
/// franchissement.
class PoiArrival {
  const PoiArrival({required this.poi, required this.distanceM});

  final NearbyPoi poi;
  final double distanceM;
}

/// Détecte l'arrivée près d'un POI — l'impulsion qui fait paraître le toast
/// d'approche (`PoiApproachToast`).
///
/// Pure, comme [TurnProximity] : la coquille lui donne la position et les POI
/// de la page, elle rend « ce POI vient d'entrer dans le rayon ».
///
/// **Une impulsion par POI, pas un niveau.** Un café qu'on longe reste « proche »
/// pendant des dizaines de secondes : pris pour un état, il relancerait le toast
/// à chaque tic. Chaque POI est donc retenu dès qu'il a été annoncé.
///
/// Elle ne décide rien de la veille : c'est la coquille qui, en veille, fait
/// rallumer l'écran au toast le temps de son affichage — sans réveiller la page
/// web, dont le voile reste posé.
///
/// Le rayon n'est pas à elle : c'est celui du site (`NearbyPois.alertM`),
/// passé à chaque appel puisqu'il voyage avec le jeu de POI.
class PoiApproach {
  final _announced = <String>{};

  /// Le toast paraît-il ? Partout sauf sur la carte **plein écran et
  /// éveillée**, où la page web a déjà sa notification POI (son, vibration,
  /// bandeau) — un second bandeau dirait la même chose deux fois. En veille, ce
  /// bandeau-là est sous 1 % de rétroéclairage : le toast passe, et rallume
  /// l'écran.
  ///
  /// Une carte posée dans une case de grille ne compte pas : le bandeau du site
  /// y reste enfermé dans la case, petit ou rogné, et le reste de la grille
  /// n'en voit rien.
  static bool showsToast({required bool mapFullScreen, required bool asleep}) =>
      !mapFullScreen || asleep;

  /// Le plus proche des POI **jamais annoncés** entrés dans le rayon, ou `null`.
  ///
  /// Tous ceux du rayon sont retenus d'un coup, même ceux qu'on ne montre pas :
  /// deux POI voisins (fontaine devant la boulangerie) ne doivent pas enchaîner
  /// deux toasts à une seconde d'intervalle.
  ///
  /// Un rayon nul ou négatif coupe l'annonce, comme côté site.
  PoiArrival? update({
    required GpsFix? fix,
    required List<NearbyPoi> pois,
    required double radiusM,
  }) {
    if (fix == null || radiusM <= 0) return null;
    PoiArrival? nearest;
    for (final poi in pois) {
      final d = GpsFix.haversineM(fix.lat, fix.lng, poi.lat, poi.lng);
      if (d > radiusM) continue;
      if (!_announced.add('${poi.type}|${poi.lat}|${poi.lng}')) continue;
      if (nearest == null || d < nearest.distanceM) {
        nearest = PoiArrival(poi: poi, distanceM: d);
      }
    }
    return nearest;
  }
}
