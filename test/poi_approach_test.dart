import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/recording/gps_fix.dart';
import 'package:sports_scope_companion/ride/nearby_pois.dart';
import 'package:sports_scope_companion/ride/poi_approach.dart';

/// Le toast d'approche : une impulsion par POI, au rayon du site.
void main() {
  final t0 = DateTime.utc(2026, 11, 29, 10);
  GpsFix at(double lat, double lng) => GpsFix(at: t0, lat: lat, lng: lng);

  const bakery = NearbyPoi(name: 'Boulangerie', type: 'bakery', lat: 46.5, lng: 6.6);
  // ~30 m au nord de la boulangerie.
  const water = NearbyPoi(name: 'Fontaine', type: 'drinking_water', lat: 46.50027, lng: 6.6);
  // ~50 m au sud de la boulangerie, ~80 m de la fontaine.
  final rider = at(46.49955, 6.6);

  late PoiApproach approach;
  setUp(() => approach = PoiApproach());

  test('sans position, rien', () {
    expect(approach.update(fix: null, pois: [bakery], radiusM: 100), isNull);
  });

  test('un POI dans le rayon s\'annonce, avec sa distance', () {
    final arrival = approach.update(fix: rider, pois: [bakery], radiusM: 100);

    expect(arrival?.poi, bakery);
    expect(arrival!.distanceM, closeTo(50, 2));
  });

  test('hors du rayon, rien', () {
    expect(approach.update(fix: rider, pois: [bakery], radiusM: 40), isNull);
  });

  test('un rayon nul coupe l\'annonce, comme côté site', () {
    expect(approach.update(fix: rider, pois: [bakery], radiusM: 0), isNull);
  });

  test('une seule annonce par POI, même en restant dans le rayon', () {
    approach.update(fix: rider, pois: [bakery], radiusM: 100);

    expect(approach.update(fix: rider, pois: [bakery], radiusM: 100), isNull);
  });

  test('plusieurs POI d\'un coup : le plus proche, et les autres retenus', () {
    final arrival = approach.update(fix: rider, pois: [water, bakery], radiusM: 100);

    expect(arrival?.poi, bakery);
    // La fontaine voisine ne relance pas un second toast au tic suivant.
    expect(approach.update(fix: rider, pois: [water, bakery], radiusM: 100), isNull);
  });

  group('showsToast', () {
    test('sur une page de données, toujours', () {
      expect(PoiApproach.showsToast(mapFullScreen: false, asleep: false), isTrue);
    });

    test('sur une grille qui porte la carte, éveillée ou non', () {
      // Le bandeau du site reste enfermé dans la case : la coquille passe
      // `mapFullScreen: false` pour une carte en case.
      expect(PoiApproach.showsToast(mapFullScreen: false, asleep: false), isTrue);
      expect(PoiApproach.showsToast(mapFullScreen: false, asleep: true), isTrue);
    });

    test('sur la carte plein écran éveillée, jamais : le site a sa notification', () {
      expect(PoiApproach.showsToast(mapFullScreen: true, asleep: false), isFalse);
    });

    test('sur la carte en veille, oui', () {
      expect(PoiApproach.showsToast(mapFullScreen: true, asleep: true), isTrue);
    });
  });

  group('NearbyPois.alertM', () {
    test('lu dans le message `pois`', () {
      final pois = NearbyPois.fromJson({'type': 'pois', 'pois': [], 'alert_m': 250});

      expect(pois?.alertM, 250);
    });

    test('site plus ancien, sans le champ : son défaut, 100 m', () {
      final pois = NearbyPois.fromJson({'type': 'pois', 'pois': []});

      expect(pois?.alertM, NearbyPois.defaultAlertM);
      expect(NearbyPois.defaultAlertM, 100);
    });

    test('valeur illisible : le défaut, sans lever', () {
      final pois = NearbyPois.fromJson({'type': 'pois', 'pois': [], 'alert_m': 'loin'});

      expect(pois?.alertM, NearbyPois.defaultAlertM);
    });
  });
}
