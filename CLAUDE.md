# Sports Scope Companion — Guide pour Claude

Appli Android compagnon de **sports-scope** (site Rails, repo voisin
`~/dev/sports-scope`). Elle apporte au site ce qu'un navigateur ne sait pas
faire : **capteurs BLE**, **enregistrement** `.fit`, **rétroéclairage**, et un
**tableau de bord** natif autour de la carte. `HOWTO.md` est le mode d'emploi ;
ce fichier décrit le code.

## Stack et commandes

- Flutter / Dart (SDK ≥ 3.12), Material 3, Android uniquement
- `flutter_blue_plus` (**épinglé** — l'API bouge d'une mineure à l'autre),
  `webview_flutter`, `geolocator` (service au premier plan), `audioplayers`
- Persistance : **fichiers** JSON/JSONL, pas de base. État : `ChangeNotifier` /
  `ValueNotifier`, rien d'autre.

```bash
flutter analyze          # doit rester à « No issues found! »
flutter test             # ~500 tests, sans golden ni mock
flutter run --dart-define=SPORTS_SCOPE_URL=http://192.168.1.20:3000
```

CLI sur l'hôte (pas Docker). Pas de CI. Cible par défaut
`https://sports.logicraft.ch` (`sportsScopeBaseUrl`,
`lib/navigation/navigation_target.dart`).

```
lib/
  main.dart     accueil + amorçage        account/   session, seuils, Compte
  ble/          scan, GATT, hub           dashboard/ profils de sortie
  devices/      appareils appairés        lighting/  éclairage
  navigation/   cible, pont, luminosité   phone/     baromètre, lumière, boussole
  live_share/   partage de position
  recording/    enregistreur, .fit        ride/      tableau de bord de sortie
  training/     budget de charge, TSS     ui/        tuiles partagées
  update/       nouvelle version dispo
assets/sounds/, android/…/mipmap-*/   GÉNÉRÉS (tool/radar_tones.dart, tool/app_icon.sh)
```

## Accueil et capteurs

- `HomePage` : « Naviguer », état des capteurs, cartes de ce qui manquera. La
  carte *Reprendre la navigation* n'apparaît qu'au retour d'une sortie ; sa
  cible vit dans un `ValueNotifier` de `SportsScopeApp`, **jamais sur disque**
  (la page peut avoir fini sa navigation entre deux lancements).
- **Rappel de départ** (`RideReminder.kt`, `phone/ride_reminder*.dart`, carte
  dans Réglages) : `ACL_CONNECTED` de l'appareil choisi → notification, appli
  fermée comprise, sans service permanent. Le tap ouvre une sortie libre qui
  enregistre ; rien ne démarre seul (pas de localisation depuis l'arrière-plan).
  Muette si on enregistre, et 10 min après la précédente.
- `SensorStatusStrip` : une icône par capteur connu, **vert connecté / orange
  sinon** (deux couleurs, pas plus). Connexion auto coupée = **gris barré**
  (`SensorLinkStrike`) — c'est une décision, pas une panne. Pastille batterie
  seulement sous un capteur **connecté**.
- `DeviceLinker` (une seule instance, dans `main.dart`) : **mémoriser à la
  connexion, jamais au tap**. La reconnexion part de l'état de l'adaptateur
  (au lancement il vaut `unknown`).

### Rattacher un capteur

`autoConnect` ne rattrape pas les capteurs qui émettent par à-coups (capteur
de puissance endormi). D'où un balayage (8 s toutes les ~53 s) qui rattache en
direct ce qu'il voit (`attachNow`). À ne pas défaire :

- `attachNow` **déconnecte avant de reconnecter**, sinon « already connecting ».
- Après un rattachement direct, `_attachedDirectly` repose l'attente
  `autoConnect` (flutter_blue_plus ferme le canal sinon).
- `devicesToReattach` (pur) : `autoConnect` **et** capacité gardée par le
  profil. Le profil ne peut que restreindre ; un appareil sans capacité connue
  passe.
- Le minuteur tourne en permanence ; le guetteur écoute tout scan.

### Hub

- **Classement des capteurs** : l'ordre de `known_devices.json` (glissé sur la
  page Capteurs, `KnownDevicesStore.rankOf`) ; nouveau venu en dernier, une
  reconnexion ne déplace rien. `SourcePriorityGate` (un par type de mesure,
  boutons et batterie exclus) filtre avant `samples` : le mieux classé qui parle
  l'emporte, relève après 5 s sans mesure utile ; **un pouls nul n'est pas une
  mesure** (zéro watt ou tour, si). `RelayGate`, calibration puissance et
  `brakeConnection` suivent le même ordre.
- **TTL d'affichage 8 s** (`displayTtl`, sous le `sensorTtl` 10 s de
  l'enregistreur) : un capteur muet s'affiche `—`. Di2 n'expire pas, radar a sa
  péremption (`radarViewFor`, 6 s).

## Le WebView de navigation

**On ne réécrit pas la navigation web en Dart** : l'appli affiche la page du
site et lui apporte les capteurs. `NavigationWebController`
(`ride/navigation_web_view.dart`) est **créé une fois par sortie** ; changer de
tracé passe par `openTarget()`, jamais par un contrôleur neuf.

| Sens | Mécanisme |
|---|---|
| appli → page | JS : `window.sportsScopeCompanion.push(…)`, `.setOccluded(…)`, `.configureTraveledPath(…)` |
| page → appli | canal `SportsScopeCompanion`, un JSON par message (`ready`, `nav`, `rider_profile`, `screen`, `pois`, `training_budget`, `voice_reroute`…), trié dans `_onPageMessage` |

- `push()` porte `traveledPath` **en incrémental** ; `reset: true` + tout
  l'historique seulement après rechargement (`SensorBridge.notifyPageReloaded`,
  sur `onPageFinished` et `ready`). Points en `{lat, lng}` : la conversion
  GeoJSON se fait côté Rails.
- Un envoi vers une page sans pont est **perdu, jamais fatal**.
- Côté site : `companionBridge.ts`, `RouteNavigation.vue`. **Toucher au
  protocole = modifier les deux dépôts.**

### Compte et API authentifiées

- `AccountPage` = le site en WebView (pas de Keycloak natif). `PopScope` pour
  que le retour système défasse l'étape d'auth ; l'écran **se referme seul au
  front de connexion** (`SignInWatcher`, pur — un front, pas un état ; `null`
  n'efface pas « déconnecté »). La flèche du haut fait `Navigator.pop`. Au
  retour `true` : rafraîchir catalogue + profils en parallèle.
- **Aucun jeton côté Dart** : la session est un cookie du pot partagé. Pour une
  API, un WebView hors écran fait le `fetch(..., {credentials: 'same-origin'})`
  (`RouteCatalogFetch`). **`Accept: application/json` est indispensable** (401
  propre vs redirection HTML). Catalogue en cache disque ; le tracé en cours
  (`localStorage` `sportsScope.navSession`) **jamais** en cache.

| URL | Effet |
|---|---|
| `/navigate?fresh=1` | carte nue (`NavigationTarget.free()`) — `fresh` doit survivre à `/auth/handoff` |
| `/navigate` | reprend le tracé mémorisé (`resume()`) |
| `/routes/<token>/navigate` | cet itinéraire |

Un lien entrant sans token part toujours à neuf.

## Les profils de sortie (`lib/dashboard/`)

**Le site décrit le tableau de bord** (`GET /api/companion_settings`) :
`RidePreset` (pas `RideProfile`, qui se confondrait avec `RiderProfile`) porte
pages, bandeaux, capteurs, radar, éclairage, écran, boutons, rappels, col. Le
choix se fait **au départ** (`choosePreset`), rappelé en tête de
`NavigationPickerSheet` dès deux profils. Taper un itinéraire présélectionne le
profil de son `activity` (`presetForActivity`) ; sans correspondance, le choix
courant reste.

Pages : `map` (facultative, déplaçable), `grid` (`rows`×`cols`, spans, **ne
défile pas**), `list` (défile, 1–4 colonnes). Chaque composant a un `mode`.

**`CompanionSettings.parse` ne lève jamais** — garanties testées :
1. Rien d'exploitable → `RidePreset.builtIn` (le tableau de bord d'avant).
2. Au plus une carte. 3. Au moins une page.
4. Grille : spans rognés, origine hors grille rejetée, recouvrement → la
   première posée gagne.
5. Liste : `cols` ≤ 4, colonne d'un bloc **ramenée** dans l'intervalle ; toute
   la page défile d'un bloc (idem `LapBlocksLayout`).
6. Bandes : 1–4 mesures. 7. **Capteur absent = activé.** 8. Clés/modes
   inconnus ignorés.

Le menu d'actions n'est **pas configurable** (seule sortie nommée).

- **Transport** : comme `RouteCatalogFetch`, **une fois par lancement** dans
  `SportsScopeApp`, échec muet. `CompanionSettingsStore` garde le **document
  brut** + la clé du profil choisi ; un document sans profil exploitable est
  **refusé**.
- **Capteurs** : absent = activé ; le profil ne fait que restreindre ;
  désactiver ≠ déconnecter. **GPS coupé** ⇒ `RideRecorder.start()` n'attend ni
  permission ni fix ; distance/D+ affichent `—` (`recorder.gpsEnabled`), le
  `.fit` garde 0.
- **Sans carte** (home-trainer) : pas de WebView, pas de pont, retour auto
  inerte, **pas de veille**. Vitesse depuis `recorder.lastFix.speedMps`.
- **Budget de charge** (`lib/training/`) : seul composant hors capteurs,
  **calculé par le site** (`useTrainingPlan.ts`), poussé par le pont →
  `TrainingBudgetStore`. Il **se périme** (date dans le titre). Le TSS de la
  sortie en cours est calculé ici (`rideTss` : NP/FTP, puis cardio/seuil, puis
  intensité par défaut). Sans carte, le composant le dit plutôt que d'afficher
  des zéros.

## Partage de position (`lib/live_share/`)

Lien public `/live/:token`, valable **tant qu'on ne l'arrête pas et que l'appli
n'est pas fermée** — d'où un `LiveShareController` au niveau de
`SportsScopeApp`, son propre abonnement GPS (même flux que l'enregistreur) et
aucun passage par la page web. Menu : accueil (onglet Départ), menu ⋮ de sortie,
bloc `live_share` ; avec ou sans carte.

- Ouverture avec la session (WebView hors écran + jeton CSRF), puis envois et
  arrêt avec la **clé du partage** (`X-Live-Key`, connexion réutilisée), **deux
  dépôts**
  (`LiveSharesController#push`/`finish`).
- Fermeture : `LiveShareGuard.kt` (balayage des récentes, retour qui détruit
  l'activité) ; sinon arrêt au lancement suivant (`live_share.json`) ; en
  dernier recours le site expire après 4 h sans nouvelles (signe de vie chaque
  minute, même sans fix).

- **Capteurs, sur demande** (`setSensors`, interrupteur de la feuille, éteint
  par défaut, gardé dans `live_share.json.sensors`) : pendant un enregistrement,
  lots toutes les 30 s (`sampleRows`, format partagé avec `LiveShare` côté
  site), lus à la suite par `RideStore.pointsAfter` ; l'offset n'avance qu'après
  un envoi réussi, `reset` au changement de sortie. Éteindre efface côté site.
  Chaque lot porte le sport du profil (`RidePreset.sport`).

## Boutons

**D-Fly (Di2)**, trois étages : décodage (`di2_buttons.dart`, le D-Fly classe
lui-même le geste) → résolution (`Di2ButtonGesturePolicy`, `resolve()` en filet)
→ répartition (`_dispatchButtonGesture` dans `RidePreset.buttons`).

- `ButtonAction.parse` rend `null` sur l'inconnu. `GoToPageAction` vise une
  **clé stable** (`RidePageSpec.key`), jamais un index. Les clés de page sont
  générées par le site (`CompanionSettings.page_key`, unique par profil, après
  un premier « Enregistrer »).
- Veille : `requestSleep`/`requestWake` ; `ToggleSleepAction` tranche sur
  `ScreenPolicy.dimmed`. Sonnette : `_buttonBell` à part.
- Absent = canal 1 page précédente, canal 2 page suivante, rien sur 3–4.

**Télécommande BT** (HID/AVRCP, invisible à flutter_blue_plus) :
`RemoteKeys.kt` + `MediaSession`, `ButtonSettings.remote`. Mesuré sur téléphone :

- la session doit **jouer vraiment** (`AudioTrack` de silence, sans focus
  audio), et reprendre la priorité (`reclaim`) quand une musique démarre ;
- **absent = rien** : la session n'est prise que si `hasRemote` ; une fois
  prise, lecture/suivant/précédent ne pilotent plus la musique, le volume sans
  action est rendu au système ;
- gestes déduits des délais (`RemoteKeyGesturePolicy`) : on n'attend que si
  le double-clic (300 ms) ou l'appui long (600 ms) a une action ;
- appui long lecture/pause = assistant Android, sauf via le **service
  d'accessibilité** `RemoteKeyService.kt` (inerte hors sortie, activé à la
  main). Diagnostic : `Debug → Télécommande`.

**Voix** (`ride/voice_command.dart`, `voice_answers.dart`) : annulations
(guidage, entraînement) **confirmées**, recalcul sans confirmation
(`voiceReroute`, deux dépôts). Mesure absente : se taire, jamais « zéro ».
Titres rapprochés avec tolérance (`similarWords`). « Au départ » =
`RideRecorder.startFix`. Listes de 5 **affichées, pas lues** (question posée une fois, puis écoute), ordinal dans la page affichée, numéro =
celui écrit. Destination : l'appli ne fait que retirer l'amorce
(`parseNavigation`, « cherche / trouve-moi » compris) ; « la Migros la plus
proche », « gare d'Auvernier » sont compris par le site (`poiIntent`).

## Le tableau de bord de sortie (`lib/ride/`)

`RideShellPage` : plein écran, rétroéclairage, zones obstruées, pages.

- **Pile** : WebView au fond, monté et peint **en permanence** (une vue
  plateforme démontée cesse de suivre le cycliste) ; pages de données
  par-dessus. **Tous les enfants de la pile ont une `ValueKey`** — sans elle,
  Flutter réapparie par rang et le `PageView` perd sa position.
- **Catalogue circulaire** : `PageView` infini, index brut replié par
  `pageOf()`. `RidePreset.mapPageIndex` sait où est la carte, ou qu'il n'y en a
  pas.
- **Retour** : au plus trois crans existants — page → carte (ou 1re page),
  puis page web égarée (`pageLeftTarget` compare les *chemins*), puis sortie.
  **Aucune confirmation** ; la coquille rend `NavigationTarget.resume()` que
  l'accueil repropose. « Revenir à l'accueil » est écrit au bas du menu.
  L'enregistrement continue.
- **Pages de données = cumul, bandeau = instant.** Hors enregistrement, rien
  (pas de zéros). Temps par zone depuis des **histogrammes**
  (`hrHistogram`/`powerHistogram`, 5 bpm / 25 W) repliés à l'affichage
  (`zoneSharesOf`) ; une carte cardio et une puissance, chaque vide nomme sa
  mesure.
- **Bandeau** (`RideBottomBand`) : zones **uniquement** depuis les seuils du
  site ; sans seuil `LTHR ?`/`FTP ?` (et `ThresholdGap` sur l'accueil). Mesure
  et zone peintes en aplats d'**une seule table** (`ui/zone_colors.dart`, Z1
  bleu → Z5 rouge, Z6–7 violets pour la puissance).

| Geste | Effet |
|---|---|
| glissé **un doigt** sur la carte | page précédente / suivante |
| **deux doigts** / pincement sur la carte | MapLibre |
| tap sur la carte | page web |
| appui long immobile 700 ms, carte seulement | veille (site) |
| bande de bord `MapEdgeHandle` | page précédente / suivante |
| glissé sur le bandeau | jeu de valeurs, jamais page |
| tap sur les watts / leur zone | calibration puissance |

**Sur la carte, c'est le nombre de doigts qui tranche** — ce qui suppose que le
site déplace sa carte à deux doigts (**deux dépôts liés**). Le `PageView` est
sous `IgnorePointer` sur la carte ; `MapSwipeZone` récupère le glissé d'un
doigt et **se retire avant la victoire** dès qu'un second doigt se pose (un
geste à deux doigts ne change jamais de page). Le glissé est poussé tel quel
(`ScrollPosition.drag`) ; **la physique du `PageView` ne change jamais** et
**la couche de glissé reste toujours montée**.

### Retour automatique, radar, alertes

Décision dans des classes pures : `AutoReturnPolicy`, `RideAlertSource`,
`TurnProximity`, `radarViewFor`, `RadarAlertVoice`, `RadarWakePolicy`,
`RideReminderPolicy`, `PoiApproach`. Non négociable :

- **`arrived` est une impulsion** (collant côté web) : détecter le front.
- **`absent` n'est pas `clear`**, ni à l'écran ni au son.
- **Le cycliste a le dernier mot** : changement de page manuel pendant une
  alerte = retour auto suspendu jusqu'à extinction.
- Chien de garde, boussole, POI lisent `recorder.lastFix` : **hors
  enregistrement, pas de position**.

- **Radar en veille** : allume l'écran et affiche `RadarWakePage` (hors
  catalogue), maintien 5 s, « Voie libre » / « Radar perdu ». Banc d'essai :
  `RadarDebugPage` (icône ◎, page Capteurs), qui monte les vrais widgets.
- **Rappels** (`RidePreset.reminders`) : comptés sur le temps **roulé**
  (`recorder.recorded`), **semés sur le temps déjà roulé** au montage, son
  `BellSound` (`_reminderBell`), canal `reminderAwake` 10 s, rappels
  coïncidents fusionnés. Marchent sans carte.
- **POI** : rayon du site (`alert_m`, 0 coupe, défaut 100 m), une impulsion
  par POI, toast 5 s + canal `poiAwake`. **Ne réveille pas la page web.** Pas de
  toast sur la carte plein écran éveillée (`showsToast`).
- **Col** : `start.wav`/`end.wav` (`ClimbAlertPlayer`) sur le front déjà
  stabilisé par `ClimbEdgePolicy` (un seul détecteur). `climb.sounds` absent =
  activé. `climb.expandedByDefault` (faux par défaut) fixe l'état de départ de
  chaque col au même front ; le col simulé l'applique aussi, mais ne sonne pas.

## La veille (carte seulement)

**Seul le site gère la veille**, par appui long de 700 ms (`useSleepHold.ts`) ;
l'ancienne couche appli (`lib/sleep/`) a été retirée. Le tap n'endort rien. La
page demande la luminosité par le message `screen` (`ScreenPolicy`).

L'appli doit **rendre le doigt** à la page assez tôt : une vue plateforme ne
reçoit ses événements qu'en gagnant l'arène. `OneFingerHorizontalDragRecognizer`
abandonne donc après **150 ms immobile** (réarmé à chaque mouvement, jusqu'à
`sleepHoldDrift` = 16 px, aligné sur `HOLD_MOVE_TOL_PX` du site) ou sur un geste
franchement vertical.

**Rallumer le temps de l'événement, puis rendre la veille sans que la page la
redemande** : la demande est retenue, jamais annulée. Canaux combinés par un
« et » dans `ScreenPolicy._settle` :

| Source | Décide | Comment |
|---|---|---|
| véhicule | appli (`RadarWakePolicy`) | `radarAwake`, page radar, site endormi |
| POI | appli (`PoiApproach`) | toast + `poiAwake`, site endormi |
| virage | site (`navAutoWake.ts`) | la page sort de veille puis s'y remet |

Véhicule + virage : la page réveillée efface la page radar ; retour à 1 % quand
tout est fini. Scénarios dans `test/sleep_wake_scenarios_test.dart`. Le réveil
demandé par l'appli au front d'alerte passe par `requestAutoWake()` →
`sleepWake` (pas `sleepExit`, réservé au manuel), virage seulement
(`RideAlert.wakesPage`). **Deux dépôts.** Sans carte : plus de veille du tout.

## Relais BLE vers une montre (`lib/ble/relay/`)

Le téléphone en périphérique (`BleRelay.kt`) rediffuse cardio, puissance,
vitesse/cadence (`relayableKinds`) — réglage local (`RelayStore`), **éteint par
défaut**. Trames brutes octet pour octet ; `RelayGate` = une source par mesure,
relève à 5 s. Modifier une case redémarre le relais. Services ajoutés **un par
un** (`addService` refuse en silence avant `onServiceAdded`). Mesuré
(Forerunner 965) : **la montre doit avoir coupé sa liaison au téléphone**.

## Puissance

- **Calibration** (seule écriture sur un capteur) : Control Point 0x2A66,
  s'abonner **d'abord**, écrire `0x0C`. `power_calibration.dart` pur, offset
  **signé**, `calibrationResponseOf` ignore les autres procédures.
  `calibratePower()` ne lève jamais (délai 15 s). Accessible depuis Capteurs,
  menu Effort et tap sur les watts (`showPowerCalibrationFor`, un message par
  cas).
- **FTMS** (`decoders/indoor_bike.dart`) : vitesse + résistance ; watts/cadence
  FTMS seulement si l'appareil n'a pas son propre profil. Bit 0 inversé. Lecture
  seule. La vitesse FTMS donne sa distance au `.fit` sans GPS.
- **Vélo imprécis** (`TrainerPowerModel`) : `P = a·cadence^b` par niveau
  (b = 1 supposé avec un seul relevé), interpolation entre niveaux, jamais
  d'extrapolation. Sans FTMS, niveau saisi à la main / composant `brake_level`
  (− / +, glissé 50 px ; jeton aussi côté site). Correction appliquée dans
  `SensorHub._calibrated` avant `_samples` ; **trames brutes non corrigées**.

## Capteurs du téléphone (`lib/phone/`)

`PhoneSensors.kt`, un `EventChannel` par capteur, chacun facultatif.

- **Baromètre → D+** (le GPS fait ±6 m) : calé sur le GPS **une fois par
  sortie**, le GPS ne reprend **jamais** la main ensuite. JSONL garde `balt` et
  `hpa`.
- **Lumière → éclairage** : sous `nightLux` nuit, au-dessus de `dayLux` jour,
  entre les deux le soleil décide. La nuit mesurée court-circuite l'hystérésis
  à l'entrée, pas à la sortie.
- **Boussole → cap à l'arrêt** seulement, après validation contre la course GPS
  (`CompassHeading`, moyenne circulaire, corrige un montage de travers). Publié
  dans `headingDeg` (deux dépôts). Téléphone supposé à plat. Verrouillage
  (`CompassBadge`, `RiderCompass.forced`) : cap poussé toutes les 200 ms
  (`_compassTick`). En grille, la pastille suit la case carte.

## Ajouter un capteur BLE

Un `SensorProfile` dans `sensorProfiles` (`ble/sensor_profile.dart`) + un
`CharacteristicDecoder` qui **ne lève jamais** (`readOnConnect` pour qui ne
notifie qu'au changement, `reset()` après reconnexion). Une capacité nouvelle
demande une ligne dans `SensorSettings.allows` (switch exhaustif).

## Enregistrement et persistance

Fichiers réécrits via temporaire renommé (`known_devices.json`,
`site_session.json`, `rider_profile.json`, `companion_settings.json`…). Sorties
en **ajout** :

```
rides/<date>/session.json   résumé, toutes les 30 s
rides/<date>/points.jsonl   un point par seconde
```

Le `.fit` est **reconstruit du JSONL** à chaque export (le JSONL garde ce que le
`.fit` ne porte pas). Cadencement régulier, pas déclenché par le GPS : un point
sans position est une information. **Calories : kcal = kJ** de travail
mécanique ; sans capteur de puissance, pas de calories.

## Mises à jour hors Play Store (`lib/update/`)

`UpdateChecker`, une fois par lancement, `/api/companion_version` (public).
Ordre par **`versionCode`**, comparaison **strictement supérieure**.
`CompanionRelease.parse` ne lève jamais ; échec muet. Ouvre la page **dans
Chrome** (`url_launcher`, externe).

## Icône

PNG générés par `tool/app_icon.sh` (Chrome headless) depuis `tool/icon/*.svg`.
Pastille Bluetooth **collée au glyphe**, pas au coin (zone sûre 66/108 dp) ;
**pas de couche `monochrome`** (la rune disparaîtrait) ; le liseré noir sépare
les deux jaunes.

## Conventions

- **Commentaires en français, disant le _pourquoi_**, jamais une paraphrase.
- Lints `flutter_lints` + `prefer_final_locals` + `avoid_print` (`debugPrint`
  avec préfixe `[hub]`, `[profil]`…).
- Mesure absente : **`—`, jamais `0`**.
- **Toute confirmation se tranche aussi d'un glissé** (`SwipeConfirm` :
  droite = accepter, gauche = annuler ; tailles lisibles via le thème du
  dialogue). Exclus : boîtes à saisie et listes de choix.
- Tests unitaires réels, sans mock. Dans `testWidgets`, **E/S disque dans
  `tester.runAsync()`**.

## Pièges connus

- `arrived` collant côté web : détecter le front.
- **`applicationId` (`ch.logicraft.sports.companion`) et clé de signature sont
  définitifs.** Release signée via `android/key.properties` ; sans clé le build
  échoue (exprès). `+N` du pubspec = `versionCode`, à incrémenter.
- **Debug et release ne cohabitent pas** : `INSTALL_FAILED_UPDATE_INCOMPATIBLE`
  ; chercher le paquet dans tous les profils (espace privé Pixel). Voir
  `HOWTO.md`.
- App Link `https://` inactif tant que le site ne publie pas l'empreinte ;
  session via `sportsscope://` + jeton à usage unique.
  `WellKnownController` ne sert qu'un paquet.
- Keycloak ne marche pas depuis le téléphone contre le serveur de dev : tester
  contre la prod.
- Le commentaire Drift de `known_devices_store.dart` est un reste : pas de Drift.
