import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import 'account/account_page.dart';
import 'account/home_map_card.dart';
import 'account/map_style_choice.dart';
import 'account/rider_profile_store.dart';
import 'training/training_budget_store.dart';
import 'account/site_session.dart';
import 'account/threshold_gap.dart';
import 'ble/relay/ble_relay.dart';
import 'ble/relay/relay_store.dart';
import 'ble/sensor_hub.dart';
import 'ble/trainer_calibration_store.dart';
import 'dashboard/companion_settings_fetch.dart';
import 'dashboard/companion_settings_store.dart';
import 'dashboard/preset_picker.dart';
import 'ui/formats.dart';
import 'ui/full_screen_dialog.dart';
import 'ui/map_style_thumb.dart';
import 'dashboard/ride_preset.dart';
import 'devices/device_linker.dart';
import 'devices/adv_sniff_page.dart';
import 'devices/gatt_sniff_page.dart';
import 'devices/known_devices_store.dart';
import 'devices/sensor_status_strip.dart';
import 'devices/sensors_page.dart';
import 'account/cookie_flush.dart';
import 'live_share/live_share.dart';
import 'live_share/live_share_platform.dart';
import 'live_share/live_share_sheet.dart';
import 'navigation/handoff_exchange.dart';
import 'navigation/screen_dimmer.dart';
import 'navigation/navigation_picker_sheet.dart';
import 'navigation/navigation_target.dart';
import 'navigation/route_catalog_fetch.dart';
import 'navigation/route_catalog_store.dart';
import 'network/data_saver.dart';
import 'phone/ride_reminder.dart';
import 'phone/ride_reminder_card.dart';
import 'phone/debug_log_page.dart';
import 'phone/phone_sensors.dart';
import 'phone/remote_keys_debug_page.dart';
import 'phone/rider_compass.dart';
import 'ride/climb_debug_page.dart';
import 'ride/radar_debug_page.dart';
import 'ride/ride_shell_page.dart';
import 'ride/blocks/block_card.dart' show BlockCard;
import 'recording/gps_source.dart';
import 'recording/simulated_gps.dart';
import 'recording/ride_recorder.dart';
import 'recording/ride_store.dart';
import 'recording/rides_page.dart';
import 'recording/ride_sync.dart';
import 'training_program/training_program.dart';
import 'training_program/training_program_catalog_store.dart';
import 'training_program/training_program_fetch.dart';
import 'training_program/workout_picker_sheet.dart';
import 'ride/radar_alert_sound.dart';
import 'ride/radar_severity.dart';
import 'ride/widgets/radar_frame.dart';
import 'ride/widgets/radar_side_gauge.dart';
import 'update/update_card.dart';
import 'update/update_checker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Le catalogue est lu avant le premier écran : la liste des capteurs connus
  // doit être là dès l'affichage, sinon elle apparaîtrait après coup.
  final devices = await KnownDevicesStore.open();
  // Le magasin de sorties, lui, n'est qu'un chemin sur le disque : l'ouvrir ici
  // évite un `Future` de plus dans l'arbre de widgets.
  final rides = await RideStore.open();
  // L'état de session est lu avant le premier écran pour la même raison : le
  // bandeau « non connecté » doit être juste dès l'affichage, pas apparaître
  // après coup.
  final session = await SiteSession.open();
  // Les seuils du cycliste sont relus au démarrage : ils viennent du site, donc
  // une sortie lancée hors réseau n'aurait sinon aucune zone à afficher.
  final riderProfile = await RiderProfileStore.open();
  // Le budget de charge est relu pour la même raison, et une de plus : c'est
  // précisément la sortie qui part sans réseau — en montagne, un dimanche matin —
  // où l'on se demande jusqu'où pousser.
  final trainingBudget = await TrainingBudgetStore.open();
  // Et les itinéraires du compte, pour la même raison encore : on choisit son
  // tracé au départ, c'est-à-dire à l'endroit de la sortie où le réseau manque
  // le plus souvent.
  final routes = await RouteCatalogStore.open();
  // Les programmes d'entraînement, même raison que les itinéraires : on en
  // choisit un au départ, ou en pleine sortie, sac au dos, sans réseau.
  final trainingPrograms = await TrainingProgramCatalogStore.open();
  // Les profils de sortie, enfin : ils décident du tableau de bord et des
  // capteurs, donc ils doivent être là avant le premier écran — et surtout avant
  // qu'on puisse lancer un enregistrement depuis l'accueil.
  final settings = await CompanionSettingsStore.open();
  // L'économie de données, enfin : lue avant le premier écran pour que le
  // réglage choisi lors d'une sortie précédente reste visible dès l'accueil,
  // plutôt que de retomber sur « désactivée » jusqu'au premier changement.
  final dataSaver = await DataSaverStore.open();
  final relaySettings = await RelayStore.open();
  final trainerCalibration = await TrainerCalibrationStore.open();
  runApp(
    SportsScopeApp(
      trainerCalibration: trainerCalibration,
      relaySettings: relaySettings,
      devices: devices,
      rides: rides,
      session: session,
      riderProfile: riderProfile,
      trainingBudget: trainingBudget,
      routes: routes,
      trainingPrograms: trainingPrograms,
      settings: settings,
      dataSaver: dataSaver,
    ),
  );
}

class SportsScopeApp extends StatefulWidget {
  const SportsScopeApp({
    super.key,
    required this.devices,
    required this.rides,
    required this.session,
    required this.riderProfile,
    required this.trainingBudget,
    required this.routes,
    required this.trainingPrograms,
    required this.settings,
    required this.dataSaver,
    required this.relaySettings,
    required this.trainerCalibration,
  });

  /// Les relevés qui corrigent la puissance d'un vélo d'appartement — voir
  /// `TrainerPowerModel`. Au niveau de l'application : le hub les lit à chaque
  /// trame, quel que soit l'écran ouvert.
  final TrainerCalibrationStore trainerCalibration;

  final KnownDevicesStore devices;
  final RideStore rides;
  final RouteCatalogStore routes;

  /// Les programmes d'entraînement du compte — même rôle que [routes], pour
  /// le sélecteur du FAB « Entraînement » et celui du menu ⋮ en pleine
  /// sortie.
  final TrainingProgramCatalogStore trainingPrograms;
  final SiteSession session;
  final RiderProfileStore riderProfile;

  /// Le budget de charge, tenu à jour par la page de navigation comme les
  /// seuils. Il appartient à l'application : une sortie ouverte par un lien
  /// entrant doit trouver le même.
  final TrainingBudgetStore trainingBudget;

  /// Les profils de sortie et celui qu'on a choisi.
  final CompanionSettingsStore settings;

  /// L'économie de données — voir `DataSaverStore`. Appartient à
  /// l'application, comme les autres réglages du compte : il doit survivre au
  /// retour à l'accueil et être visible avant même de partir.
  final DataSaverStore dataSaver;

  /// Ce que le relais Bluetooth laisse passer vers une montre (voir `BleRelay`).
  final RelayStore relaySettings;

  @override
  State<SportsScopeApp> createState() => _SportsScopeAppState();
}

class _SportsScopeAppState extends State<SportsScopeApp> {
  /// Le hub vit au-dessus des écrans : les capteurs restent connectés quand on
  /// passe de la page de diagnostic à la navigation, et un lien entrant peut
  /// ouvrir la navigation sans repasser par la page des capteurs.
  late final _hub = SensorHub(
    rankOf: widget.devices.rankOf,
    trainerCalibration: widget.trainerCalibration,
  );

  /// Les capteurs du téléphone lui-même : baromètre (dénivelé), luminosité
  /// (éclairage) et boussole (cap à l'arrêt). Une seule façade, partagée — rien
  /// ne s'allume tant que personne ne s'abonne.
  final _phone = const AndroidPhoneSensors();

  /// L'enregistreur vit au même étage que le hub, et pour la même raison : une
  /// sortie commencée sur l'écran des capteurs doit continuer pendant toute la
  /// navigation, et survivre au retour en arrière.
  late final _recorder = RideRecorder(
    hub: _hub,
    store: widget.rides,
    phone: _phone,
    // Le vrai GPS, sauf quand la page de simulation du site prend la main.
    gps: const SwitchableGpsSource(),
  );

  /// La boussole vit au niveau de l'application comme le hub, mais ne tourne
  /// que pendant la navigation : c'est la coquille de sortie qui l'allume et
  /// l'éteint (`RideShellPage`).
  late final _compass = RiderCompass(phone: _phone);

  /// Le relais vers une montre, au même étage que le hub dont il rediffuse les
  /// trames : il doit survivre aux allers-retours entre l'accueil et la sortie.
  late final _relay = BleRelay(hub: _hub, store: widget.relaySettings);

  /// Le rattachement des capteurs, au même étage encore : son balayage doit
  /// continuer pendant la sortie, là où un capteur qui décroche est le plus
  /// coûteux et où aucun écran ne peut le relancer.
  late final _linker = DeviceLinker(
    hub: _hub,
    devices: widget.devices,
    // Une fonction et non une valeur : le balayage tourne depuis le lancement,
    // et le profil se choisit plus tard, au départ.
    sensorsOf: () => widget.settings.preset.sensors,
  );

  /// Le partage de position, à cet étage : le lien vit autant que l'appli, pas
  /// autant que la sortie.
  late final _liveShare = LiveShareController(
    gps: const SwitchableGpsSource(),
    store: LiveShareStore.open(),
    history: () async {
      final session = _recorder.session;
      if (!_recorder.isActive || session == null) return const [];
      return widget.rides.points(session.id);
    },
    sport: () => widget.settings.preset.sport,
    samples: (lastId, offset) async {
      final id = _recorder.isActive ? _recorder.session?.id : lastId;
      if (id == null) return null;
      final next = await widget.rides.pointsAfter(id, id == lastId ? offset : 0);
      return (id: id, points: next.points, offset: next.offset);
    },
  );

  final _navigatorKey = GlobalKey<NavigatorState>();
  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;

  /// La sortie qu'on vient de quitter, pour que l'accueil sache la reproposer.
  ///
  /// À cet étage et pas dans l'accueil : la navigation s'ouvre aussi par un
  /// lien entrant, qui ne passe par aucun écran. Rien n'en est écrit sur
  /// disque, volontairement — au prochain lancement, la page peut avoir fini sa
  /// navigation, et une reprise gardée d'un jour sur l'autre proposerait un
  /// tracé qui n'existe plus (voir `RouteCatalogFetch`).
  final _resume = ValueNotifier<NavigationTarget?>(null);

  /// Le contrôle de mise à jour, à cet étage pour n'interroger le site **qu'une
  /// fois par lancement** : l'accueil se reconstruit à chaque retour de sortie,
  /// et un contrôle dans son `initState` rejouerait la requête à chaque
  /// aller-retour.
  final _updates = UpdateChecker();

  /// Le statut du dernier rafraîchissement des profils de sortie.
  ///
  /// Sur une install fraîche, le lancement à froid interroge le site **avant**
  /// qu'un lien entrant n'ait eu la chance de poser sa session (le
  /// `handoffToken` ne s'échange contre un cookie que dans le WebView de
  /// navigation, une fois la sortie ouverte) : ce premier appel répond alors
  /// `signedOut`, et le document reste vide pour toute la sortie qui suit.
  /// Garder ce statut permet à [_openLink] de savoir, au retour de cette
  /// sortie, qu'il vaut la peine de rattraper le document — plutôt que de
  /// refaire la requête à chaque lien alors qu'elle a déjà réussi.
  SettingsFetchStatus? _settingsStatus;

  @override
  void initState() {
    super.initState();
    _listenForLinks();
    _linker.start();
    unawaited(_liveShare.closeOrphan());
    _recorder.addListener(_tellReminder);
    // Après la première image : la navigation a besoin du navigateur.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(RideReminder.listen(_startFromReminder)),
    );
    // Sans `await` : le premier écran ne doit rien attendre du réseau, et être
    // hors ligne avant de partir est le cas banal.
    unawaited(_updates.check());
    unawaited(_refreshSettings());
  }

  void _tellReminder() =>
      unawaited(RideReminder.setRecording(_recorder.isActive));

  /// La notification de départ touchée : une sortie libre, sur le profil en
  /// cours. Une sortie déjà enregistrée n'a rien à relancer. Si un écran est
  /// déjà empilé (peut-être une sortie ouverte sans enregistrer), on démarre
  /// sans en ouvrir une seconde par-dessus.
  Future<void> _startFromReminder() async {
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted || _recorder.isActive) return;

    if (_navigatorKey.currentState?.canPop() ?? false) {
      final preset = widget.settings.preset;
      await _startRecording(
        context,
        _recorder,
        preset.sensors,
        preset.lapSeries,
      );
      return;
    }

    await openNavigation(
      context,
      target: const NavigationTarget(),
      hub: _hub,
      devices: widget.devices,
      recorder: _recorder,
      compass: _compass,
      session: widget.session,
      riderProfile: widget.riderProfile,
      trainingBudget: widget.trainingBudget,
      routes: widget.routes,
      trainingPrograms: widget.trainingPrograms,
      settings: widget.settings,
      dataSaver: widget.dataSaver,
      liveShare: _liveShare,
      resume: _resume,
    );
  }

  /// Les profils de sortie, **une fois par lancement** en temps normal — comme
  /// le contrôle de version, et pas comme le catalogue d'itinéraires.
  ///
  /// Ces réglages changent au plus une fois par mois, alors que les itinéraires
  /// changent la veille d'une sortie : les accrocher au rafraîchissement du
  /// catalogue coûterait un chargement de WebView hors écran à chaque ouverture
  /// de la feuille de départ, pour un document identique.
  ///
  /// Un échec est **muet**, même convention que le contrôle de version : hors
  /// ligne avant de partir est le cas banal, le cache fait autorité, et « les
  /// réglages n'ont pas pu être relus » n'est pas une information à poser sur
  /// l'écran d'avant-départ. Le statut, lui, est gardé (voir [_settingsStatus])
  /// — c'est [_openLink] qui décide s'il vaut la peine de réessayer.
  Future<SettingsFetchStatus> _refreshSettings() async {
    final status = await refreshCompanionSettings(
      widget.settings,
      trainingBudget: widget.trainingBudget,
    );
    _settingsStatus = status;
    // Le 401 propre du site est la seule preuve fiable de la session dans le
    // pot de cookies : sans cette écriture, une session ouverte par un lien
    // entrant (jeton échangé hors écran) laissait l'accueil sur « non connecté »,
    // seul l'écran Compte écrivant `site_session.json`.
    switch (status) {
      case SettingsFetchStatus.ok:
        await widget.session.record(true);
        await flushWebViewCookies();
      case SettingsFetchStatus.signedOut:
        await widget.session.record(false);
      default:
        break;
    }
    return status;
  }

  /// « Ouvrir dans l'appli » depuis le site, ou un lien d'itinéraire partagé.
  ///
  /// Le flux suffit : `uriLinkStream` émet le lien initial puis les suivants (cf. le
  /// README d'app_links). Y ajouter un `getInitialLink()` ouvrait la navigation DEUX
  /// fois au démarrage à froid — sans conséquence tant que les deux pages étaient
  /// identiques, fatal depuis que le lien porte un jeton de session à usage unique :
  /// la première ouverture le consommait, la seconde le trouvait déjà utilisé et
  /// retombait en anonyme… par-dessus la première, connectée. C'est cette page-là
  /// qu'on voyait.
  void _listenForLinks() {
    _linkSub = _appLinks.uriLinkStream.listen(_openLink);
  }

  Future<void> _openLink(Uri uri) async {
    var target = NavigationTarget.parse(uri);
    if (target == null) {
      debugPrint('[links] lien ignoré : $uri');
      return;
    }

    // Un `handoffToken` dit que le site nous croit connectés — mais la session
    // qu'il porte ne s'ouvre normalement que dans le WebView de navigation
    // (`NavigationTarget.url`), une fois `RideShellPage` déjà monté. Si ce
    // lancement n'a, lui, jamais vu de session valide (install fraîche, ou
    // connexion faite entre-temps sur le site), `settings.select` ci-dessous
    // choisirait le profil sur un document encore vide et la sortie
    // démarrerait sur le profil de repli — précisément le bug rapporté.
    //
    // On échange donc le jeton nous-mêmes, ici, avant que quoi que ce soit ne
    // s'ouvre : ça laisse le temps de rafraîchir les profils avec une session
    // désormais valide, et de choisir le bon avant la première image de la
    // carte. Jamais si `_settingsStatus` est déjà `ok` : la session existait
    // alors avant ce lien, et le WebView de navigation fera l'échange lui-même
    // comme d'habitude — pas de round-trip de plus sur l'usage quotidien.
    if (target.handoffToken != null &&
        _settingsStatus != SettingsFetchStatus.ok) {
      final handoffToken = target.handoffToken!;
      // Cet aller-retour peut prendre plusieurs secondes (deux WebViews hors
      // écran, l'un après l'autre) : sans rien à l'écran, ça se lit comme une
      // appli qui ne répond plus, alors qu'elle télécharge.
      final exchanged = await _withConnectingDialog(() async {
        // Le résultat de l'échange n'est pas lu : `onPageFinished` n'atteste
        // pas que le jeton a été accepté (un jeton refusé finit aussi sur
        // `/robots.txt`, en anonyme), et à l'inverse un délai dépassé
        // (mesuré : « pas de réponse en 12 s ») n'empêche pas le serveur
        // d'avoir déjà consommé ce jeton à usage unique. Le rendre à la
        // navigation le ferait rejouer, refusé, par-dessus une session déjà
        // posée — donc une carte anonyme, au mauvais fond. Seule une réponse
        // authentifiée tranche.
        await const HandoffExchange().run(handoffToken);
        return await _refreshSettings() == SettingsFetchStatus.ok;
      });
      if (exchanged) target = target.withoutHandoffToken();
    }

    await openNavigation(
      _navigatorKey.currentContext,
      target: target,
      hub: _hub,
      devices: widget.devices,
      recorder: _recorder,
      compass: _compass,
      session: widget.session,
      riderProfile: widget.riderProfile,
      trainingBudget: widget.trainingBudget,
      routes: widget.routes,
      trainingPrograms: widget.trainingPrograms,
      settings: widget.settings,
      dataSaver: widget.dataSaver,
      liveShare: _liveShare,
      resume: _resume,
      // Filet : si l'échange ci-dessus a échoué (hors ligne, jeton déjà
      // périmé) ou n'a pas eu lieu, `target` garde son jeton et le WebView de
      // navigation va tenter l'échange lui-même en roulant. S'il aboutit, la
      // session n'existera qu'au retour de cette sortie — c'est là qu'il vaut
      // la peine de rattraper les profils pour la prochaine fois.
      onHandoffRideEnded: _refreshSettings,
    );
  }

  /// Une boîte non interactive, le temps d'une action réseau qu'on ne peut pas
  /// éviter avant d'ouvrir la sortie (voir [_openLink]).
  ///
  /// `showDialog` insère sa route de façon synchrone — c'est ce qui permet de
  /// la refermer par un simple `pop()` juste après [action], sans jamais avoir
  /// laissé passer une image sans elle. Pas de bouton, pas de retour système
  /// (`PopScope(canPop: false)`) : rien à faire d'autre qu'attendre, et il ne
  /// faut pas qu'un appui malheureux abandonne l'échange en cours.
  Future<T> _withConnectingDialog<T>(Future<T> Function() action) async {
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return action();

    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 20),
                Expanded(child: Text('Connexion à ton compte…')),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      return await action();
    } finally {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    _recorder.removeListener(_tellReminder);
    _updates.dispose();
    _resume.dispose();
    _linker.dispose();
    _liveShare.dispose();
    _relay.dispose();
    unawaited(_compass.stop());
    _recorder.dispose();
    _hub.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sports Scope',
      navigatorKey: _navigatorKey,
      theme: _appTheme(),
      navigatorObservers: [routeObserver],
      home: HomePage(
        devices: widget.devices,
        settings: widget.settings,
        dataSaver: widget.dataSaver,
        liveShare: _liveShare,
        hub: _hub,
        linker: _linker,
        relay: _relay,
        relaySettings: widget.relaySettings,
        recorder: _recorder,
        compass: _compass,
        rides: widget.rides,
        session: widget.session,
        riderProfile: widget.riderProfile,
        trainingBudget: widget.trainingBudget,
        routes: widget.routes,
        trainingPrograms: widget.trainingPrograms,
        resume: _resume,
        updates: _updates,
      ),
    );
  }
}

/// Ouvre la navigation, après avoir obtenu la position.
///
/// La permission est demandée ici et pas dans la page : le WebView ne sait pas
/// la réclamer lui-même, il se contente de relayer une autorisation que
/// l'application doit déjà détenir. Sans elle, la carte s'afficherait sans
/// jamais suivre le cycliste — une panne silencieuse.
Future<void> openNavigation(
  BuildContext? context, {
  required NavigationTarget target,
  required SensorHub hub,
  required KnownDevicesStore devices,
  required RideRecorder recorder,
  required RiderCompass compass,
  required SiteSession session,
  required RiderProfileStore riderProfile,
  required TrainingBudgetStore trainingBudget,
  required RouteCatalogStore routes,
  required TrainingProgramCatalogStore trainingPrograms,
  required CompanionSettingsStore settings,
  required DataSaverStore dataSaver,
  required ValueNotifier<NavigationTarget?> resume,
  LiveShareController? liveShare,

  /// Appelé au retour de la sortie, mais seulement si [target] porte encore un
  /// [NavigationTarget.handoffToken] à ce moment-là.
  ///
  /// C'est un **filet**, pas le chemin normal : `_openLink` échange déjà le
  /// jeton lui-même avant d'appeler cette fonction quand c'est nécessaire (voir
  /// `HandoffExchange`), et retire alors [NavigationTarget.handoffToken] de
  /// `target` — auquel cas ce callback ne sert plus à rien pour cette sortie.
  /// S'il reste malgré tout un jeton ici (l'échange préalable a échoué : hors
  /// ligne, jeton déjà périmé), c'est que le WebView de navigation a fait
  /// l'échange lui-même en roulant ; si une session s'est ouverte comme ça,
  /// c'est seulement à ce retour qu'elle a une chance d'avoir servi, d'où le
  /// rattrapage ici plutôt qu'avant. `null` pour un appel qui ne vient pas d'un
  /// lien entrant (feuille de départ, reprise) : là, la session — s'il y en a
  /// une — était déjà connue avant d'ouvrir la sortie, rien à rattraper.
  Future<void> Function()? onHandoffRideEnded,
}) async {
  if (context == null || !context.mounted) return;

  // Une simulation GPS ne survit pas à la sortie qui l'a lancée : sans cette
  // remise à zéro, le vrai GPS resterait ignoré pour toutes les suivantes.
  SimulatedGps.instance.reset();

  // Le profil choisi sur le site (modale de la page de partage) prime sur celui
  // déjà retenu dans l'appli : c'est un choix plus frais, fait pour CETTE sortie.
  // Une clé inconnue (profil supprimé depuis) ne fait pas échouer — `select`
  // retombe sur le premier profil, comme n'importe quelle clé périmée.
  if (target.presetKey != null) {
    await settings.select(target.presetKey!);
    if (!context.mounted) return;
  }

  // Programme d'entraînement couplé au lien (`?workout=<token>`), avec ou
  // sans itinéraire — pas un sous-mode de la navigation, une cible à part que
  // `RideRecorder` porte. Résolu et attaché AVANT de démarrer
  // l'enregistrement ci-dessous : c'est ce qui permet à `RideRecorder.start`
  // de déclarer `workoutLapSeries` dès le premier tour 0 plutôt que d'avoir à
  // toucher `preset.lapSeries`. Un jeton introuvable (programme supprimé
  // depuis, site injoignable) laisse simplement la sortie partir sans lui —
  // même tolérance que pour un `presetKey` inconnu.
  if (target.workoutToken != null) {
    final program = await fetchSharedTrainingProgram(target.workoutToken!);
    if (!context.mounted) return;
    if (program != null) recorder.startWorkout(program);
  }

  final preset = settings.preset;

  // La permission n'est demandée que si quelque chose s'en sert. Un profil de
  // home-trainer n'a ni carte à suivre ni trace à écrire : lui réclamer la
  // position serait une question sans objet, et la refuser bloquerait une sortie
  // qui n'en a pas besoin.
  if (preset.hasMap || preset.sensors.gps) {
    final status = await Permission.location.request();
    if (!context.mounted) return;

    if (!status.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sans autorisation de position, la navigation ne peut pas '
            'te suivre.',
          ),
        ),
      );
      return;
    }
  }

  // L'enregistrement démarre toujours, sans question : une sortie enregistrée
  // depuis le début vaut mieux qu'une sortie rattrapée en route. Seul un
  // `autoRecord: false` explicite (choix « sans enregistrer » fait sur le site)
  // le saute ; `null` (lien plus ancien, navigation choisie dans l'appli) démarre.
  if (!recorder.isActive) {
    if (target.autoRecord != false) {
      await _startRecording(
        context,
        recorder,
        preset.sensors,
        preset.lapSeries,
      );
    }
    if (!context.mounted) return;
  }

  final left = await Navigator.of(context).push<NavigationTarget>(
    MaterialPageRoute(
      builder: (_) => RideShellPage(
        target: target,
        preset: preset,
        hub: hub,
        devices: devices,
        // La boussole ne sert qu'avec une carte, et le profil peut la couper.
        compass: preset.sensors.compass ? compass : null,
        // Indépendant de la ligne ci-dessus : la batterie du téléphone n'a
        // pas de réglage pour la couper (voir `RideShellPage.phone`), elle ne
        // doit pas disparaître avec la boussole.
        phone: compass.phone,
        recorder: recorder,
        session: session,
        riderProfile: riderProfile,
        trainingBudget: trainingBudget,
        routes: routes,
        trainingPrograms: trainingPrograms,
        companionSettings: settings,
        dataSaver: dataSaver,
        liveShare: liveShare,
        // Ce que le tableau de bord mesure part au site au prochain
        // rafraîchissement : son éditeur cesse alors de supposer un téléphone.
        onGridMeasured: settings.recordGrid,
      ),
    ),
  );

  // Ce que la coquille rend en partant : de quoi rouvrir la sortie là où on
  // l'a laissée. C'est la contrepartie du départ sans confirmation — rentrer
  // ne coûte qu'un tap, repartir non plus.
  if (left != null) resume.value = left;

  // Le profil a changé pendant la sortie (commande vocale « change de
  // profil ») : la coquille le fige au départ, on la rouvre dessus au même
  // endroit. Sans carte, `left` est nul : la reprise part alors d'une cible vide.
  if (context.mounted && settings.preset.key != preset.key) {
    return openNavigation(
      context,
      target: left ?? const NavigationTarget(),
      hub: hub,
      devices: devices,
      recorder: recorder,
      compass: compass,
      session: session,
      riderProfile: riderProfile,
      trainingBudget: trainingBudget,
      routes: routes,
      trainingPrograms: trainingPrograms,
      settings: settings,
      dataSaver: dataSaver,
      liveShare: liveShare,
      resume: resume,
    );
  }

  // La session que le jeton de ce lien a pu ouvrir n'existait pas encore
  // avant la sortie (voir la doc de [onHandoffRideEnded]) : c'est seulement
  // maintenant qu'elle a une chance d'avoir servi.
  if (target.handoffToken != null) await onHandoffRideEnded?.call();
}

/// Démarre l'enregistrement, et dit si ça a échoué.
Future<void> _startRecording(
  BuildContext context,
  RideRecorder recorder,
  SensorSettings sensors,
  Set<String> lapSeries,
) async {
  try {
    await recorder.start(sensors: sensors, lapSeries: lapSeries);
  } on GpsUnavailable catch (e) {
    if (!context.mounted) return;
    await _tellRecordingFailed(context, e.message);
  } catch (e) {
    if (!context.mounted) return;
    await _tellRecordingFailed(context, 'Enregistrement impossible : $e');
  }
}

/// Dit qu'on partira sans trace.
///
/// Une dialogue et pas un `SnackBar` : la navigation s'ouvre dans la seconde et
/// recouvrirait le message avant qu'il ait été lu. Le cycliste doit savoir en
/// partant que rien ne sera enregistré — il le découvrirait sinon en rentrant.
Future<void> _tellRecordingFailed(BuildContext context, String message) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Sortie non enregistrée'),
      content: Text('$message\n\nLa navigation s\'ouvre quand même.'),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Continuer'),
        ),
      ],
    ),
  );
}

/// L'accueil : partir rouler, et voir avant de partir que tout répond.
///
/// Ce n'est ni l'écran de sortie — la navigation est dans [RideShellPage] — ni
/// l'écran d'appairage, qui est une sous-page ([SensorsPage]). Ici on trouve le
/// bouton « Naviguer », l'état des capteurs connus en une rangée d'icônes, et
/// les quelques cartes qui disent ce qui manquera sur la route (session du
/// site, seuils, enregistrement).
/// Prévient les écrans qui en dépendent (l'accueil) quand une page se pose par-dessus ou se
/// retire : c'est ce qui permet de rendre la veille à la page ouverte, et de la reprendre.
///
/// Limité aux **pages** (`PageRoute`) : une feuille du bas ou une boîte de dialogue ne rend pas
/// la veille — on est encore en train de choisir sur l'accueil.
final RouteObserver<PageRoute<dynamic>> routeObserver =
    RouteObserver<PageRoute<dynamic>>();

/// Le thème de l'appli : **sombre**, comme le tableau de bord de sortie et le site, avec
/// l'orange pour tout ce qui se touche (boutons pleins et flottants, curseurs, cases). Le
/// vert d'état « connecté » (`Colors.teal`) n'en fait pas partie : c'est un signal, pas un
/// accent.
///
/// `primary` est posé à la main : `ColorScheme.fromSeed` en sombre en tire un orange pâle
/// (pêche), qui ne ressemble plus à un bouton orange.
ThemeData _appTheme() {
  const orange = Color(0xFFFF9800);
  // Le fond de la sortie : un anthracite presque noir pour la page, `BlockCard.background`
  // pour les cartes — c'est ce qui fait lire l'accueil et la navigation comme une seule appli.
  // Posés à la main : le thème sombre généré depuis une teinte orange donne un brun chaud, plus
  // clair, qui ne ressemble pas au tableau de bord.
  const page = Color(0xFF0F1113);
  const card = BlockCard.background;
  const raised = Color(0xFF2A2E33);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: orange,
        brightness: Brightness.dark,
      ).copyWith(
        primary: orange,
        onPrimary: Colors.black,
        surface: page,
        surfaceContainerLowest: page,
        surfaceContainerLow: card,
        surfaceContainer: card,
        surfaceContainerHigh: raised,
        surfaceContainerHighest: raised,
        surfaceTint: Colors.transparent,
        // Les teintes « conteneur » du schéma généré (brun, vert olive, rose) jurent entre elles
        // sur l'accueil : trois familles seulement, toutes dérivées de la carte — l'orange pour ce
        // qu'on touche en premier, le rouge pour une alerte, le gris relevé pour le reste.
        primaryContainer: Color.alphaBlend(
          orange.withValues(alpha: 0.22),
          card,
        ),
        onPrimaryContainer: const Color(0xFFFFE0B2),
        secondaryContainer: raised,
        onSecondaryContainer: const Color(0xFFE3E3E3),
        tertiaryContainer: raised,
        onTertiaryContainer: const Color(0xFFE3E3E3),
        errorContainer: Color.alphaBlend(
          const Color(0xFFF2564B).withValues(alpha: 0.25),
          card,
        ),
        onErrorContainer: const Color(0xFFFFDAD6),
      );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: page,
    appBarTheme: const AppBarTheme(
      backgroundColor: page,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: const CardThemeData(
      color: card,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: orange,
      foregroundColor: Colors.black,
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.devices,
    required this.hub,
    required this.linker,
    required this.relay,
    required this.relaySettings,
    required this.recorder,
    required this.compass,
    required this.rides,
    required this.session,
    required this.riderProfile,
    required this.trainingBudget,
    required this.routes,
    required this.trainingPrograms,
    required this.settings,
    required this.dataSaver,
    required this.resume,
    required this.updates,
    this.liveShare,
  });

  final KnownDevicesStore devices;

  /// Les profils de sortie. Cet écran ne les affiche pas : il les passe au
  /// sélecteur de départ, seul endroit où l'on choisit son vélo, et à
  /// l'enregistrement lancé d'ici, qui doit partir avec les mêmes capteurs.
  final CompanionSettingsStore settings;

  /// L'économie de données — voir `DataSaverStore`. Réglable ici, avant de
  /// partir (forfait limité connu d'avance), et depuis le menu ⋮ d'une sortie
  /// déjà commencée.
  final DataSaverStore dataSaver;

  /// La sortie qu'on vient de quitter, s'il y en a une. Elle appartient à
  /// l'application et non à cet écran : un lien entrant ouvre la navigation
  /// sans passer par ici, et sa sortie doit se retrouver dans la même carte.
  final ValueNotifier<NavigationTarget?> resume;

  /// Le rattachement des capteurs. Il appartient à l'application : son
  /// balayage doit continuer pendant la sortie, écran empilé par-dessus.
  final DeviceLinker linker;
  final BleRelay relay;
  final RelayStore relaySettings;

  /// Les itinéraires du compte, pour le sélecteur de navigation.
  final RouteCatalogStore routes;

  /// Les programmes d'entraînement du compte, pour le FAB « Entraînement ».
  final TrainingProgramCatalogStore trainingPrograms;

  /// Le hub appartient à l'application, pas à cet écran : les capteurs doivent
  /// rester connectés quand on passe en navigation.
  final SensorHub hub;

  /// L'enregistreur, pour la même raison que le hub.
  final RideRecorder recorder;

  /// La boussole, pour la même raison encore — et parce qu'elle ne s'allume
  /// qu'une fois la navigation ouverte.
  final RiderCompass compass;

  final RideStore rides;

  /// La session du site, partagée avec la navigation : elle appartient à
  /// l'application, pas à cet écran.
  final SiteSession session;

  /// Les seuils du cycliste, transmis à la navigation qui les tient à jour
  /// depuis le site. Cet écran ne les affiche pas, il signale seulement ce qui
  /// leur manque pour que les zones du bandeau de sortie existent.
  final RiderProfileStore riderProfile;

  /// Le budget de charge, transmis à la navigation qui le tient à jour depuis le
  /// site. Cet écran ne l'affiche pas — un budget se lit en roulant, pas avant.
  final TrainingBudgetStore trainingBudget;

  /// Le contrôle de mise à jour, interrogé une fois au lancement par
  /// l'application. Cet écran ne fait que montrer son résultat, quand il y en a
  /// un.
  final UpdateChecker updates;

  /// Le partage de position — nul seulement dans les tests qui n'en ont pas.
  final LiveShareController? liveShare;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with RouteAware, WidgetsBindingObserver {
  var _adapterState = BluetoothAdapterState.unknown;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;

  KnownDevicesStore get _devices => widget.devices;
  SensorHub get _hub => widget.hub;
  RideRecorder get _recorder => widget.recorder;

  void _openSensors() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SensorsPage(
          devices: _devices,
          hub: _hub,
          linker: widget.linker,
          relay: widget.relay,
          relaySettings: widget.relaySettings,
        ),
      ),
    );
  }

  /// Incrémenté au retour de « Mes sorties » : on a pu y envoyer ou supprimer des sorties, la carte
  /// de synchro de l'accueil relit alors le disque.
  final _ridesRevision = 0;

  /// Le nombre de sorties (avec des points, hors celle qui roule) : la pastille
  /// de l'onglet « Sorties ». Relu au lancement, quand l'enregistrement démarre
  /// ou s'arrête (une sortie vient d'apparaître) et au retour de « Mes sorties »
  /// (on a pu en supprimer).
  var _ridesCount = 0;
  var _recorderWasActive = false;

  Future<void> _reloadRidesCount() async {
    final sessions = await widget.rides.list();
    final count = syncableRides(
      sessions,
      activeId: _recorder.session?.id,
    ).length;
    if (mounted && count != _ridesCount) setState(() => _ridesCount = count);
  }

  void _onRecorderChanged() {
    final active = _recorder.isActive;
    if (active == _recorderWasActive) return;
    _recorderWasActive = active;
    unawaited(_reloadRidesCount());
  }

  /// Le banc d'essai du radar. Sa place est ici et pas dans un écran caché : le
  /// jour où le décodage du Varia sera confirmé, c'est de cette page qu'on
  /// partira pour comparer ce qu'affiche une vraie voiture à ce qu'affiche une
  /// voiture simulée.
  void _openRadarSimulator() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const RadarDebugPage()));
  }

  /// Le banc d'essai du col : juger la pastille et le graphique gradué sans
  /// attendre de grimper un vrai col.
  void _openClimbDebug() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ClimbDebugPage()));
  }

  /// Banc d'essai temporaire, le temps d'identifier la caractéristique D-Fly
  /// des boutons Di2 — voir `devices/gatt_sniff_page.dart`.
  void _openGattSniff() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => GattSniffPage(hub: _hub)));
  }

  /// Banc d'essai : les annonces BLE de ce qui ne se connecte à rien
  /// (télécommande de lampe…) — voir `devices/adv_sniff_page.dart`.
  void _openAdvSniff() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const AdvSniffPage()));
  }

  /// Banc d'essai temporaire, le temps de vérifier en sortie la détection de
  /// dérive de la boussole — voir `phone/debug_log_page.dart`. Utile en
  /// particulier loin de tout `adb` : le journal reste lisible sur le
  /// téléphone, et se copie pour être renvoyé une fois rentré.
  /// Banc d'essai temporaire : ce que la télécommande Bluetooth envoie
  /// vraiment, avant de lui donner un rôle — voir `phone/remote_keys_debug_page.dart`.
  void _openRemoteKeys() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const RemoteKeysDebugPage()));
  }

  void _openDebugLog() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DebugLogPage()));
  }

  /// L'écran Compte, et **ce qu'il faut aller chercher au retour**.
  ///
  /// La page rend `true` quand la connexion vient d'aboutir. Ça n'est pas une
  /// politesse : tout ce que le site réserve aux connectés a été demandé en vain
  /// jusque-là — la liste d'itinéraires est vide, les profils de sortie sont
  /// restés sur le tableau de bord intégré. Sans ce rattrapage, il fallait
  /// relancer l'appli pour que la connexion serve à quelque chose, ou ouvrir la
  /// feuille de départ en espérant qu'elle rafraîchisse.
  Future<void> _openAccount() async {
    final justSignedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AccountPage(session: widget.session)),
    );

    if (justSignedIn != true || !mounted) return;
    await _fetchWhatTheSessionUnlocks();
  }

  /// Les deux choses que seule une session ouverte permet de lire.
  ///
  /// En parallèle : ce sont deux WebViews hors écran indépendants, et les
  /// enchaîner doublerait l'attente devant un écran qui vient déjà de changer.
  ///
  /// Les échecs sont **muets**, comme partout ailleurs : le cache fait autorité,
  /// et « le rafraîchissement a échoué » n'est pas une information à poser sur
  /// l'écran d'avant-départ. Ce qui se dit, en revanche, c'est la connexion
  /// elle-même — c'est ce que le cycliste vient de faire, et il doit savoir que
  /// ça a pris.
  Future<void> _fetchWhatTheSessionUnlocks() async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Connecté — récupération de tes itinéraires…'),
        duration: Duration(seconds: 2),
      ),
    );

    await Future.wait([
      _fetchRoutes(),
      refreshCompanionSettings(
        widget.settings,
        trainingBudget: widget.trainingBudget,
      ),
    ]);
  }

  /// Relit les profils (et le budget de charge) sur le site, **en tâche de fond**, quand on
  /// touche l'un des deux gros boutons du bas — Naviguer ou Entraînement. C'est le
  /// moment où l'on s'apprête à partir : un profil retouché sur l'ordinateur y arrive sans
  /// attendre le prochain lancement de l'appli.
  ///
  /// Ne bloque rien : la feuille s'ouvre tout de suite, et la requête (un WebView hors écran,
  /// environ une seconde) finit pendant qu'on choisit — avant d'avoir touché « Partir » en
  /// pratique. Une seule requête à la fois (un second tap pendant la première la rejoint),
  /// et muette comme celle du lancement : un échec garde le cache, rien à dire à l'écran.
  Future<void>? _settingsSync;

  void _syncProfiles() {
    _settingsSync ??= refreshCompanionSettings(
      widget.settings,
      trainingBudget: widget.trainingBudget,
    ).then<void>((_) {}).whenComplete(() => _settingsSync = null);
  }

  Future<void> _fetchRoutes() async {
    final result = await const RouteCatalogFetch().run();
    if (result.status != RouteFetchStatus.ok) return;
    await widget.routes.record(result.routes);
  }

  /// Le radar sur l'accueil : mêmes gouttières, même cadre et mêmes tonalités
  /// que pendant la sortie, dès qu'un radar est connecté. Rien tant qu'il n'y
  /// en a pas (`RadarSeverity.absent`), et pas de message « route dégagée ».
  late final RadarViewNotifier _radar;
  final _radarVoice = RadarAlertVoice();
  final _radarSound = RadarAlertPlayer();

  void _onRadar() {
    // Lue dans tous les cas : c'est elle qui tient le front des escalades.
    final cue = _radarVoice.read(_radar.value.severity);
    if (cue != null && widget.settings.preset.radar.sounds) {
      _radarSound.play(cue);
    }
  }

  Widget _radarOverlay() => ValueListenableBuilder<RadarView>(
    valueListenable: _radar,
    builder: (context, radar, _) {
      if (radar.severity == RadarSeverity.absent) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        child: Stack(
          children: [
            for (final side in RadarGaugeSide.values)
              Positioned(
                left: side == RadarGaugeSide.left ? 0 : null,
                right: side == RadarGaugeSide.right ? 0 : null,
                top: 0,
                bottom: 0,
                width: RadarSideGauge.width,
                child: RadarSideGauge(view: radar, side: side),
              ),
            Positioned.fill(child: RadarFrame(severity: radar.severity)),
          ],
        ),
      );
    },
  );

  @override
  void initState() {
    super.initState();

    // La navigation, elle aussi, constate l'état de la session : revenir d'une
    // sortie doit rafraîchir le bandeau ici.
    WidgetsBinding.instance.addObserver(this);
    _radar = RadarViewNotifier(
      _hub.latestRadar,
      closeM: widget.settings.preset.radar.closeM,
      rangeM: widget.settings.preset.radar.rangeM,
    )..addListener(_onRadar);
    unawaited(_radarSound.warmUp());
    widget.session.addListener(_onSessionChanged);
    _recorderWasActive = _recorder.isActive;
    _recorder.addListener(_onRecorderChanged);
    unawaited(_reloadRidesCount());

    // La reconnexion est déclenchée par l'état de l'adaptateur, pas par
    // `initState` : au lancement, `adapterStateNow` vaut encore `unknown` — il
    // n'est renseigné qu'une fois le flux écouté. Tester l'état ici ne
    // reconnectait donc jamais rien.
    //
    // Passer par le flux couvre aussi le Bluetooth allumé après coup, cas
    // banal : on ouvre l'appli, puis on active le Bluetooth.
    _adapterSub = FlutterBluePlus.adapterState.listen((state) {
      if (!mounted) return;
      setState(() => _adapterState = state);
      // Rien à rafraîchir à la main derrière : la rangée de capteurs se
      // reconstruit sur le magasin, et un capteur qui répond y est réécrit
      // (`remember`) au moment même où il passe à « connecté ».
      if (state == BluetoothAdapterState.on) {
        unawaited(widget.linker.reconnectKnown());
      }
    });
  }

  /// L'accueil garde l'écran allumé tant qu'il est **sous les yeux** : on y prépare sa sortie
  /// (profil, itinéraire, capteurs), et un téléphone qui s'endort au milieu d'un choix fait
  /// perdre le fil. Les pages qu'on ouvre par-dessus décident de leur veille elles-mêmes
  /// (`didPushNext` la rend), et on la reprend au retour (`didPopNext`).
  final _screen = ScreenDimmer();

  void _keepAwake(bool on) => unawaited(_screen.setKeepScreenOn(on));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) routeObserver.subscribe(this, route);
  }

  @override
  void didPush() => _keepAwake(true);

  @override
  void didPopNext() => _keepAwake(true);

  @override
  void didPushNext() => _keepAwake(false);

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _keepAwake(false);
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_onSessionChanged);
    _recorder.removeListener(_onRecorderChanged);
    _adapterSub?.cancel();
    _radar.removeListener(_onRadar);
    _radar.dispose();
    unawaited(_radarSound.dispose());
    // Le hub n'est pas fermé ici : il survit à cet écran.
    super.dispose();
  }

  /// Retour de l'appli au premier plan : un profil retouché sur le site pendant
  /// qu'elle dormait est relu sans attendre le prochain tap sur un gros bouton.
  ///
  /// Seulement quand **l'accueil est l'écran visible** : en pleine sortie, la
  /// navigation est empilée dessus et un profil qui change sous elle n'a rien à
  /// y faire. Et pas plus d'une fois par [_resumeSyncEvery] — un aller-retour
  /// rapide vers une autre appli ne vaut pas un WebView hors écran.
  static const _resumeSyncEvery = Duration(minutes: 2);
  DateTime? _lastResumeSync;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final now = DateTime.now();
    final last = _lastResumeSync;
    if (last != null && now.difference(last) < _resumeSyncEvery) return;
    _lastResumeSync = now;
    _syncProfiles();
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  /// Choix de ce qu'on navigue.
  ///
  /// Le chemin normal reste le lien depuis le site (« Ouvrir dans l'appli »),
  /// qui arrive en lien entrant et court-circuite tout ceci. Ce panneau est là
  /// pour le reste : reprendre un de ses itinéraires, partir sans tracé, ou
  /// ouvrir un lien reçu ailleurs.
  ///
  /// La feuille ne fait que **rendre une cible** — ouvrir la navigation demande
  /// une permission et pose la question de l'enregistrement, deux choses qui
  /// n'ont rien à faire dans un sélecteur.
  Future<void> _chooseNavigation() async {
    _syncProfiles();
    // Profil sans carte : rien à choisir ni à suivre, le bouton ne fait
    // qu'enregistrer la sortie (capteurs seuls).
    if (!widget.settings.preset.hasMap) {
      await _navigate(const NavigationTarget.free());
      return;
    }
    final target = await showFullScreenDialog<NavigationTarget>(
      context,
      title: 'Itinéraire',
      builder: (_) => NavigationPickerSheet(
        catalog: widget.routes,
        settings: widget.settings,
        simulate: _simulate,
        simulateFree: _simulateFree,
      ),
    );

    if (target == null || !mounted) return;
    await _navigate(target);
  }

  /// Démarrer un programme d'entraînement seul, sans itinéraire — le cas du
  /// home-trainer ou de la course à pied. Distinct de [_chooseNavigation] :
  /// un programme n'est pas un sous-mode de la navigation, il a son propre
  /// bouton d'accueil. (Le coupler à un itinéraire se choisit côté site,
  /// dans la modale « Ouvrir dans l'application » d'un itinéraire — le lien
  /// qui en sort porte alors `?workout=` en plus du jeton de route, et c'est
  /// [openNavigation] qui le résout.)
  ///
  /// Le programme est déjà résolu (pas qu'un jeton) en sortie de la feuille :
  /// [WorkoutPickerSheet] l'a fait en le choisissant, pas la peine de le
  /// redemander au site.
  Future<void> _startWorkout() async {
    _syncProfiles();
    final program = await showFullScreenDialog<TrainingProgram>(
      context,
      title: 'Entraînement',
      builder: (_) => WorkoutPickerSheet(
        catalog: widget.trainingPrograms,
        settings: widget.settings,
      ),
    );

    if (program == null || !mounted) return;
    widget.recorder.startWorkout(program);
    await _navigate(const NavigationTarget.free());
  }

  /// Choisir le profil de la sortie depuis l'accueil : c'est le geste qu'on
  /// fait en premier — on choisit son vélo avant son itinéraire — et il doit
  /// rester possible sans même viser « Naviguer », pour l'enregistrement lancé
  /// d'ici. Le sélecteur de navigation le rappelle et le laisse changer une
  /// dernière fois, mais c'est la même feuille ([choosePreset]) aux deux
  /// endroits.
  Future<void> _navigate(NavigationTarget target) => openNavigation(
    context,
    target: target,
    hub: _hub,
    devices: widget.devices,
    recorder: widget.recorder,
    compass: widget.compass,
    session: widget.session,
    riderProfile: widget.riderProfile,
    trainingBudget: widget.trainingBudget,
    routes: widget.routes,
    trainingPrograms: widget.trainingPrograms,
    settings: widget.settings,
    dataSaver: widget.dataSaver,
    liveShare: widget.liveShare,
    resume: widget.resume,
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: _homeScaffold()),
        Positioned.fill(child: _radarOverlay()),
      ],
    );
  }

  Widget _homeScaffold() {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        // Plus de titre ni de logo : la barre ne garde que les onglets
        // (hauteur de barre d'outils nulle, la zone système reste respectée).
        appBar: AppBar(
          toolbarHeight: 0,
          bottom: TabBar(
            tabs: [
              const Tab(icon: Icon(Icons.directions_bike), text: 'Départ'),
              Tab(
                icon: Badge(
                  isLabelVisible: _ridesCount > 0,
                  label: Text('$_ridesCount'),
                  child: const Icon(Icons.history),
                ),
                text: 'Sorties',
              ),
              const Tab(icon: Icon(Icons.tune), text: 'Réglages'),
            ],
          ),
        ),
        // Trois onglets plutôt qu'une liste unique : ce qu'on touche avant de
        // partir (Départ), ce qu'on a roulé (Sorties), ce qu'on règle une fois
        // (Réglages). Chaque onglet garde son état en vie : l'enregistrement et
        // les capteurs ne doivent pas être reconstruits à chaque changement.
        body: TabBarView(
          children: [
            _tab([
              // Où l'on est, sur le fond choisi pour la navigation ; un tap change de
              // fond. Compacte : tout l'onglet doit tenir sans défiler.
              _homeMapCard(),
              // En tête de tout : quand on revient d'une sortie, c'est la seule
              // chose qu'on est venu chercher une fois le coup d'œil donné.
              _resumeCard(),
              // Bluetooth éteint, capteurs muets : autant le dire, sinon la page
              // ressemble à une panne de l'appli.
              if (_adapterState == BluetoothAdapterState.off)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.bluetooth_disabled),
                    title: const Text('Bluetooth éteint'),
                    subtitle: const Text(
                      'Les capteurs se rattacheront seuls une fois activé.',
                    ),
                    trailing: TextButton(
                      onPressed: () => FlutterBluePlus.turnOn(),
                      child: const Text('Activer'),
                    ),
                  ),
                ),
              // Une navigation anonyme n'a l'air de rien : la carte s'affiche,
              // mais sans les itinéraires du compte, avec le fond de carte par
              // défaut et des POI muets. Autant le dire au départ.
              if (widget.session.signedIn == false)
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: ListTile(
                    leading: const Icon(Icons.person_off),
                    title: const Text('Non connecté au site'),
                    subtitle: const Text(
                      'Sans session : pas d\'itinéraires '
                      'sauvegardés, fond de carte par défaut, POI indisponibles.',
                    ),
                    trailing: TextButton(
                      onPressed: _openAccount,
                      child: const Text('Se connecter'),
                    ),
                  ),
                ),
              _presetCard(),
              const SizedBox(height: 12),
              // Le profil d'abord, la navigation ensuite : c'est l'ordre du geste
              // sur la route. Deux grandes tuiles à la place des boutons
              // flottants, qui n'avaient de sens que sur une page unique.
              Row(
                children: [
                  Expanded(
                    child: ListenableBuilder(
                      listenable: widget.settings,
                      builder: (context, _) {
                        final hasMap = widget.settings.preset.hasMap;
                        return _startTile(
                          icon: hasMap
                              ? Icons.navigation
                              : Icons.fiber_manual_record,
                          label: hasMap ? 'Itinéraire' : 'Enregistrer',
                          onTap: _chooseNavigation,
                          filled: true,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _startTile(
                      icon: Icons.timer_outlined,
                      label: 'Entraînement',
                      onTap: _startWorkout,
                      filled: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _freeAndStopRow(),
              if (widget.liveShare case final liveShare?) ...[
                const SizedBox(height: 12),
                _liveShareButton(liveShare),
              ],
              const SizedBox(height: 12),
              // L'état des capteurs : la seule question à laquelle il faut
              // répondre avant de rouler.
              SensorStatusStrip(
                devices: _devices,
                hub: _hub,
                onTap: _openSensors,
              ),
            ]),
            // Onglet Sorties : les contrôles de l'enregistrement en cours (pause,
            // terminer) au-dessus de la liste de « Mes sorties », sans carte.
            _KeepAlive(
              child: Column(
                children: [
                  ListenableBuilder(
                    listenable: _recorder,
                    builder: (context, _) => _recorder.isActive
                        ? _rideControls()
                        : const SizedBox.shrink(),
                  ),
                  Expanded(
                    child: RidesPage(
                      key: ValueKey(_ridesRevision),
                      store: widget.rides,
                      recorder: _recorder,
                      riderProfile: widget.riderProfile,
                      embedded: true,
                      onChanged: _reloadRidesCount,
                    ),
                  ),
                ],
              ),
            ),
            _tab([
              _accountCard(),
              // Les capteurs aussi dans les réglages : la même carte que sur l'accueil.
              SensorStatusStrip(
                devices: _devices,
                hub: _hub,
                onTap: _openSensors,
              ),
              // Sans seuils, le bandeau de sortie n'affiche qu'un tiret à la
              // place des zones. Pas affiché en session anonyme : la carte de
              // l'onglet Départ dit déjà que rien n'est connecté.
              if (widget.session.signedIn != false) _thresholdsCard(),
              // Une mise à jour n'empêche jamais de rouler : elle ne s'affiche
              // que s'il y en a une, et s'installe dans le navigateur.
              UpdateCard(checker: widget.updates),
              const RideReminderCard(),
              _dataSaverCard(),
              _mapStyleCard(),
              _simulationCard(),
              _debugCard(),
            ]),
          ],
        ),
      ),
    );
  }

  /// Une page d'onglet : liste à marges système, gardée en vie hors écran.
  Widget _tab(List<Widget> children) => _KeepAlive(
    child: ListView(
      padding: EdgeInsets.fromLTRB(
        12,
        12,
        12,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      children: children,
    ),
  );

  /// Le profil de sortie actuel, en grand : c'est le premier choix qu'on fait
  /// (son vélo avant son itinéraire). Un tap ouvre la même feuille que le
  /// sélecteur de navigation ([choosePreset]) ; sans autre profil à choisir,
  /// la carte informe seulement.
  Widget _presetCard() => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final preset = widget.settings.preset;
      final scheme = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      final hasChoice = widget.settings.hasChoice;

      return Card(
        color: scheme.primaryContainer,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: hasChoice
              ? () {
                  _syncProfiles();
                  choosePreset(context, widget.settings);
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  child: IconTheme.merge(
                    data: const IconThemeData(size: 26),
                    child: presetLeading(preset),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PROFIL DE SORTIE',
                        style: text.labelSmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        preset.name,
                        style: text.headlineSmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: TextStyle(color: scheme.onPrimaryContainer),
                        child: presetSubtitle(context, preset),
                      ),
                    ],
                  ),
                ),
                if (hasChoice)
                  Icon(Icons.unfold_more, color: scheme.onPrimaryContainer),
              ],
            ),
          ),
        ),
      );
    },
  );

  /// Partir sans tracé, en un tap : la carte nue et la position, sans passer
  /// par le sélecteur d'itinéraires. À côté, **seulement quand une sortie est
  /// en cours**, de quoi l'arrêter d'ici — avec confirmation, un tap manqué au
  /// guidon ne doit pas couper un enregistrement.
  Widget _freeAndStopRow() => ListenableBuilder(
    listenable: Listenable.merge([_recorder, widget.settings]),
    builder: (context, _) {
      // Sans carte, la navigation libre n'a pas d'objet : cachée.
      final hasMap = widget.settings.preset.hasMap;
      return Row(
        children: [
          if (hasMap)
            Expanded(
              child: _startTile(
                icon: Icons.explore,
                label: 'Enregistrer',
                filled: true,
                onTap: () {
                  _syncProfiles();
                  _navigate(const NavigationTarget.free());
                },
              ),
            ),
          if (_recorder.isActive) ...[
            if (hasMap) const SizedBox(width: 12),
            Expanded(
              child: _startTile(
                icon: Icons.stop_circle_outlined,
                label: 'Arrêter la sortie',
                color: Theme.of(context).colorScheme.error,
                onColor: Theme.of(context).colorScheme.onError,
                onTap: _confirmStopRide,
              ),
            ),
          ],
        ],
      );
    },
  );

  /// Partager sa position sans même partir : le même menu qu'en sortie.
  Widget _liveShareButton(LiveShareController liveShare) =>
      ValueListenableBuilder<LiveShareState>(
        valueListenable: liveShare,
        builder: (context, state, _) => OutlinedButton.icon(
          onPressed: () => showLiveShareSheet(context, liveShare),
          icon: Icon(state.active ? Icons.location_on : Icons.share_location),
          label: Text(
            state.active ? 'Position partagée' : 'Partager ma position',
          ),
        ),
      );

  /// Pause / reprise et fin de la sortie en cours, en tête de l'onglet Sorties.
  Widget _rideControls() {
    final paused = _recorder.state == RecorderState.paused;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: paused ? _recorder.resume : _recorder.pause,
              icon: Icon(paused ? Icons.play_arrow : Icons.pause),
              label: Text(paused ? 'Reprendre' : 'Pause'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: _confirmStopRide,
              icon: const Icon(Icons.stop),
              label: const Text('Terminer'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmStopRide() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Arrêter la sortie ?'),
        content: Text(
          'L\'enregistrement en cours (${formatDuration(_recorder.recorded)}, '
          '${formatDistance(_recorder.distanceM)}) sera terminé et '
          'sauvegardé dans « Mes sorties ».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continuer'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Arrêter'),
          ),
        ],
      ),
    );
    if (ok == true) await _recorder.stop();
  }

  /// Grande tuile de départ : icône au-dessus du libellé, pleine ou tonale.
  Widget _startTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool filled = false,
    Color? color,
    Color? onColor,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final bg = color ?? (filled ? scheme.primary : scheme.secondaryContainer);
    final fg =
        onColor ?? (filled ? scheme.onPrimary : scheme.onSecondaryContainer);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Column(
            children: [
              Icon(icon, size: 36, color: fg),
              const SizedBox(height: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Rouvrir la sortie qu'on vient de quitter, **en un tap et là où on en
  /// était**.
  ///
  /// C'est ce qui rend le retour à l'accueil sans conséquence : on descend voir
  /// l'enregistrement ou un capteur, on remonte. Sans elle, revenir coûtait le
  /// sélecteur, l'attente de sa lecture du stockage de la page, puis le choix
  /// du bon tracé — assez pour qu'on préfère ne pas rentrer du tout.
  ///
  /// La cible est une **reprise** ([NavigationTarget.resume]) : redemander
  /// l'itinéraire par son token rechargerait le tracé depuis son début, alors
  /// que la page, elle, a gardé où l'on en était.
  ///
  /// Rien avant la première sortie, et rien au lancement suivant : la carte
  /// n'existe que dans la mémoire de l'application, pour ne jamais proposer de
  /// reprendre un tracé que la page a fini depuis longtemps.
  Widget _resumeCard() => ValueListenableBuilder<NavigationTarget?>(
    valueListenable: widget.resume,
    builder: (context, target, _) {
      if (target == null) return const SizedBox.shrink();

      return Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: ListTile(
          leading: const Icon(Icons.navigation),
          title: const Text('Reprendre la navigation'),
          subtitle: Text(
            target.label ?? 'Là où on en était.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _navigate(target),
        ),
      );
    },
  );

  /// FTP et LTHR telles que le site les connaît, et ce qui manque encore.
  ///
  /// Toujours affichée (dès qu'on est connecté) plutôt que seulement en cas de
  /// trou : c'est le seul endroit de l'appli où ces deux chiffres se lisent, le
  /// bandeau de sortie ne portant que les zones qui en découlent.
  ///
  /// Reconstruite sur le magasin plutôt que sur un `setState` : le profil arrive
  /// pendant la navigation, donc pendant que cet écran est empilé dessous et ne
  /// se redessine pas de lui-même.
  Widget _thresholdsCard() => ListenableBuilder(
    listenable: widget.riderProfile,
    builder: (context, _) {
      final profile = widget.riderProfile.profile;
      final gap = ThresholdGap.of(
        profile,
        everReceived: widget.riderProfile.updatedAt != null,
      );
      final ftp = profile.ftpWatts != null ? '${profile.ftpWatts} W' : '—';
      final lthr = profile.lthr != null ? '${profile.lthr} bpm' : '—';

      return Card(
        child: ListTile(
          leading: const Icon(Icons.stacked_bar_chart),
          title: Text('FTP $ftp · LTHR $lthr'),
          subtitle: gap == null ? null : Text(gap.detail),
          isThreeLine: gap != null,
        ),
      );
    },
  );

  /// Le fond de carte de la navigation, choisi **avant de partir** : un tap ouvre la liste des
  /// fonds et l'écrit sur le compte (`changeMapStyle`) — le même choix que dans les réglages,
  /// sans avoir à y aller. Reconstruit sur le magasin : le document arrive pendant que l'accueil
  /// est affiché.
  var _mapStyleSaving = false;

  /// Simulation du GPS pour l'itinéraire qu'on ouvre ensuite depuis « Naviguer »
  /// (page de débug du site, réservée aux admins). **Jamais mémorisée** : on ne
  /// veut pas partir en faux GPS par mégarde le jour où l'on roule pour de vrai.
  var _simulate = false;
  var _simulateFree = false;

  Widget _simulationCard() => Card(
    child: Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.bug_report_outlined),
          title: const Text('Simuler le GPS'),
          subtitle: const Text(
            'Rejoue l\'itinéraire ouvert depuis Naviguer comme position',
          ),
          value: _simulate,
          onChanged: (v) => setState(() => _simulate = v),
        ),
        if (_simulate)
          SwitchListTile(
            secondary: const Icon(Icons.explore_outlined),
            title: const Text('En navigation libre'),
            subtitle: const Text(
              'Sans itinéraire chargé, le faux GPS suit le tracé',
            ),
            value: _simulateFree,
            onChanged: (v) => setState(() => _simulateFree = v),
          ),
      ],
    ),
  );

  /// Le compte, en tête des réglages (il était dans l'en-tête). La couleur
  /// porte l'information : vert connecté, orange anonyme, gris inconnu.
  Widget _accountCard() => Card(
    child: ListTile(
      leading: Icon(
        Icons.account_circle,
        color: switch (widget.session.signedIn) {
          true => Colors.teal,
          false => Colors.orange,
          null => null,
        },
      ),
      title: const Text('Compte'),
      trailing: const Icon(Icons.chevron_right),
      onTap: _openAccount,
    ),
  );

  /// Bancs d'essai et journal : utiles en développement, pas au quotidien —
  /// rangés en bas des réglages plutôt que dans l'en-tête.
  Widget _debugCard() => Card(
    child: ExpansionTile(
      leading: const Icon(Icons.bug_report_outlined),
      title: const Text('Debug'),
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        for (final (icon, label, action) in <(IconData, String, VoidCallback)>[
          (Icons.radar, 'Simuler le radar', _openRadarSimulator),
          (Icons.landscape, 'Simuler un col', _openClimbDebug),
          (Icons.bug_report, 'Sniff GATT (D-Fly)', _openGattSniff),
          (Icons.wifi_tethering, 'Sniff annonces BLE', _openAdvSniff),
          (Icons.settings_remote, 'Télécommande', _openRemoteKeys),
          (Icons.terminal, 'Journal', _openDebugLog),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(label),
            trailing: const Icon(Icons.chevron_right),
            onTap: action,
          ),
      ],
    ),
  );

  /// Départ : la position actuelle sur le fond choisi (`HomeMapCard`).
  Widget _homeMapCard() => HomeMapCard(
    settings: widget.settings,
    dataSaver: widget.dataSaver,
    saving: _mapStyleSaving,
    onBusy: (busy) {
      if (mounted) setState(() => _mapStyleSaving = busy);
    },
  );

  /// Réglages : le fond actuel en vignette, un tap ouvre le choix.
  Widget _mapStyleCard() => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final id = widget.settings.mapStyle;
      return Card(
        child: ListTile(
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 56,
              height: 56,
              child: id == null
                  ? const Icon(Icons.map_outlined)
                  : MapStyleThumb(styleId: id),
            ),
          ),
          title: const Text('Fond de carte de navigation'),
          subtitle: Text(mapStyleLabel(widget.settings)),
          trailing: _mapStyleSaving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.chevron_right),
          onTap: _mapStyleSaving
              ? null
              : () => changeMapStyle(
                  context,
                  widget.settings,
                  onBusy: (busy) {
                    if (mounted) setState(() => _mapStyleSaving = busy);
                  },
                ),
        ),
      );
    },
  );

  /// Interrupteur « économie de données » — voir `DataSaverStore`. Réglable
  /// ici avant de partir (on sait déjà, à l'accueil, qu'on part avec un
  /// forfait limité et une carte téléchargée), et depuis le menu ⋮ d'une
  /// sortie déjà commencée, où le même interrupteur reprend cet état.
  ///
  /// Pas de couleur d'alerte comme les cartes au-dessus : ce n'est pas un
  /// problème à corriger avant de partir, juste un réglage qu'on peut avoir
  /// laissé actif d'une sortie précédente — un `Switch` ordinaire suffit à le
  /// remarquer.
  Widget _dataSaverCard() => ListenableBuilder(
    listenable: widget.dataSaver,
    builder: (context, _) => Card(
      child: SwitchListTile(
        secondary: Icon(
          widget.dataSaver.enabled ? Icons.data_saver_on : Icons.data_saver_off,
        ),
        title: const Text('Économie de données'),
        subtitle: const Text(
          'Coupe les tuiles de carte, POI, météo et catalogues en '
          'ligne — laisse le GPS, le Bluetooth et le partage de '
          'position actifs. À activer une fois la carte téléchargée '
          'hors ligne.',
        ),
        value: widget.dataSaver.enabled,
        onChanged: (value) => widget.dataSaver.setEnabled(value),
      ),
    ),
  );
}

/// Garde en vie la page d'un onglet : sans elle, `TabBarView` la démonte dès
/// qu'on en sort, et l'enregistrement ou les capteurs repartiraient de zéro.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
