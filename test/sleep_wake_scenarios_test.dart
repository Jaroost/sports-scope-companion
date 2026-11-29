import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/recording/gps_fix.dart';
import 'package:sports_scope_companion/ride/auto_return_policy.dart';
import 'package:sports_scope_companion/ride/nearby_pois.dart';
import 'package:sports_scope_companion/ride/poi_approach.dart';
import 'package:sports_scope_companion/ride/radar_wake_policy.dart';
import 'package:sports_scope_companion/ride/screen_policy.dart';

/// Les sorties de veille, scénario par scénario, telles que la coquille les
/// enchaîne : [ScreenPolicy] arbitre, [RadarWakePolicy] tient le délai du radar,
/// [PoiApproach] décide du toast, et la page web dit elle-même quand elle se
/// réveille pour un virage (`pageRequested(false)`) puis se rendort — cette
/// décision-là est testée côté site (`navAutoWake.test.ts`, dépôt Rails).
///
/// Ce qu'on vérifie ici, c'est l'écran qui en résulte : rallumé quand il le
/// faut, rendu à 1 % ensuite, **sans que la page ait à redemander sa veille**.
void main() {
  final t0 = DateTime.utc(2026, 11, 29, 10);
  const hold = Duration(seconds: 5);

  late ScreenPolicy screen;
  late RadarWakePolicy radar;
  late PoiApproach poi;
  // Le toast POI : la coquille le tient 5 s par un minuteur ; ici on rejoue
  // ses deux bouts à la main.
  late bool toastShown;

  setUp(() {
    screen = ScreenPolicy();
    radar = RadarWakePolicy(hold: hold);
    poi = PoiApproach();
    toastShown = false;
    // Le cycliste est sur la carte, la page s'est endormie.
    screen.movedTo(onMap: true);
    screen.pageRequested(true);
  });

  // Ce que fait `_updateRadarWake` à chaque trame et à chaque tic.
  void radarAt(Duration t, {required bool alerting}) {
    if (radar.update(now: t0.add(t), alerting: alerting)) {
      screen.radarAwake(radar.awake);
    }
  }

  // Ce que fait la coquille à chaque tic : `PoiApproach.update`, puis
  // `_showPoiToast` si le toast a le droit de paraître.
  void poiTick(GpsFix fix, NearbyPois pois) {
    final arrival = poi.update(fix: fix, pois: pois.pois, radiusM: pois.alertM);
    if (arrival != null &&
        PoiApproach.showsToast(mapFullScreen: true, asleep: screen.asleep)) {
      toastShown = true;
      screen.poiAwake(true);
    }
  }

  // Le minuteur du toast arrive au bout.
  void toastEnds() {
    toastShown = false;
    screen.poiAwake(false);
  }

  const bakery = NearbyPoi(name: 'Boulangerie', type: 'bakery', lat: 46.5, lng: 6.6);
  const pois = NearbyPois(pois: [bakery], filter: {}, alertM: 100);
  // ~50 m au sud du POI : dans le rayon de 100 m.
  final near = GpsFix(at: t0, lat: 46.49955, lng: 6.6);

  test('départ : en veille sur la carte, écran à 1 %', () {
    expect(screen.asleep, isTrue);
    expect(screen.dimmed, isTrue);
  });

  group('1. véhicule', () {
    test('une voiture rallume et affiche la page radar', () {
      radarAt(Duration.zero, alerting: true);

      expect(screen.dimmed, isFalse);
      expect(screen.radarWake, isTrue);
      // La page web n'a pas été réveillée : sa demande de veille tient.
      expect(screen.asleep, isTrue);
    });

    test('voiture passée : « Voie libre » pendant le maintien, puis veille', () {
      radarAt(Duration.zero, alerting: true);
      radarAt(const Duration(seconds: 2), alerting: false);

      // Le maintien : la page radar reste là pour dire « Voie libre ».
      radarAt(const Duration(seconds: 6), alerting: false);
      expect(screen.dimmed, isFalse);
      expect(screen.radarWake, isTrue);

      radarAt(const Duration(seconds: 7), alerting: false);
      expect(screen.dimmed, isTrue);
      expect(screen.radarWake, isFalse);
    });
  });

  group('2. POI', () {
    test('un POI proche fait paraître le toast et rallume l\'écran', () {
      poiTick(near, pois);

      expect(toastShown, isTrue);
      expect(screen.dimmed, isFalse);
      // Le site n'est pas réveillé : son voile reste posé sous le toast.
      expect(screen.asleep, isTrue);
      expect(screen.radarWake, isFalse);
    });

    test('le toast effacé, l\'écran retourne en veille', () {
      poiTick(near, pois);
      toastEnds();

      expect(screen.dimmed, isTrue);
    });

    test('le même POI ne rallume pas une seconde fois', () {
      poiTick(near, pois);
      toastEnds();
      poiTick(near, pois);

      expect(toastShown, isFalse);
      expect(screen.dimmed, isTrue);
    });

    test('rayon d\'alerte à 0 sur le site : ni toast ni réveil', () {
      poiTick(near, const NearbyPois(pois: [bakery], filter: {}, alertM: 0));

      expect(toastShown, isFalse);
      expect(screen.dimmed, isTrue);
    });

    test('hors du rayon du site, rien ne se passe', () {
      // Même position, mais le compte n'alerte qu'à 20 m.
      poiTick(near, const NearbyPois(pois: [bakery], filter: {}, alertM: 20));

      expect(toastShown, isFalse);
      expect(screen.dimmed, isTrue);
    });
  });

  group('3. virage', () {
    test('la page se réveille le temps du virage, puis se rendort', () {
      screen.pageRequested(false); // virage « near »
      expect(screen.dimmed, isFalse);

      screen.pageRequested(true); // virage franchi
      expect(screen.dimmed, isTrue);
    });
  });

  group('4. véhicule + virage', () {
    test('le virage montre la carte, voitures sur le côté, pas la page radar', () {
      radarAt(Duration.zero, alerting: true);
      screen.pageRequested(false);

      expect(screen.dimmed, isFalse);
      // La page radar recouvrirait le virage : c'est la carte, avec son
      // cadre et ses gouttières, qui montre les voitures.
      expect(screen.radarWake, isFalse);
    });

    test('voiture partie avant la fin du virage : veille à la fin du virage', () {
      radarAt(Duration.zero, alerting: true);
      screen.pageRequested(false);
      radarAt(const Duration(seconds: 1), alerting: false);
      radarAt(const Duration(seconds: 7), alerting: false);

      // Le virage est toujours là.
      expect(screen.dimmed, isFalse);

      screen.pageRequested(true);
      expect(screen.dimmed, isTrue);
    });

    test('virage fini avant la voiture : la page radar revient, puis veille', () {
      radarAt(Duration.zero, alerting: true);
      screen.pageRequested(false);
      screen.pageRequested(true); // virage franchi, voiture toujours là

      expect(screen.dimmed, isFalse);
      expect(screen.radarWake, isTrue);

      radarAt(const Duration(seconds: 3), alerting: false);
      radarAt(const Duration(seconds: 9), alerting: false);
      expect(screen.dimmed, isTrue);
      expect(screen.radarWake, isFalse);
    });
  });

  group('5. véhicule + POI', () {
    test('page radar et toast ensemble', () {
      radarAt(Duration.zero, alerting: true);
      poiTick(near, pois);

      expect(toastShown, isTrue);
      expect(screen.radarWake, isTrue);
      expect(screen.dimmed, isFalse);
    });

    test('toast fini avant la voiture : allumé jusqu\'à la voie libre', () {
      radarAt(Duration.zero, alerting: true);
      poiTick(near, pois);
      toastEnds();

      expect(screen.dimmed, isFalse);

      radarAt(const Duration(seconds: 2), alerting: false);
      radarAt(const Duration(seconds: 8), alerting: false);
      expect(screen.dimmed, isTrue);
    });

    test('voiture partie avant la fin du toast : allumé jusqu\'au toast', () {
      radarAt(Duration.zero, alerting: true);
      poiTick(near, pois);
      radarAt(const Duration(seconds: 1), alerting: false);
      radarAt(const Duration(seconds: 7), alerting: false);

      expect(screen.radarWake, isFalse);
      expect(screen.dimmed, isFalse);

      toastEnds();
      expect(screen.dimmed, isTrue);
    });
  });

  group('réveil demandé par l\'appli', () {
    // L'appli ne réveille la page que pour un virage, et en réveil
    // automatique (`requestAutoWake`) : la page se rendort après le virage —
    // décision testée côté site (`appWakeStep`, navAutoWake.test.ts).
    test('pour un virage, oui', () {
      expect(RideAlert.turn.wakesPage, isTrue);
    });

    test('hors-trace et arrivée, non : la page les montre sur son voile', () {
      expect(RideAlert.offRoute.wakesPage, isFalse);
      expect(RideAlert.arrival.wakesPage, isFalse);
      expect(RideAlert.none.wakesPage, isFalse);
    });
  });
}
