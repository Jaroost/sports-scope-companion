import 'dart:math' as math;
import 'dart:ui' show DisplayFeature, DisplayFeatureType;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../dashboard/dashboard_block.dart'
    show BellMode, LeaveRideMode, RadarMode, RouteMode, SleepMode, ToggleWorkoutMode;
import '../../dashboard/metric_id.dart';
import '../../dashboard/ride_preset.dart';
import '../../recording/ride_recorder.dart';
import '../blocks/bell_block.dart';
import '../blocks/button_set_block.dart';
import '../blocks/leave_ride_block.dart';
import '../blocks/map_command_block.dart';
import '../blocks/torch_block.dart';
import '../blocks/voice_command_block.dart';
import '../blocks/media_command_block.dart';
import '../blocks/radar_block.dart';
import '../blocks/route_block.dart';
import '../blocks/sleep_block.dart';
import '../blocks/toggle_pause_block.dart';
import '../blocks/toggle_workout_block.dart';
import '../radar_severity.dart';
import '../blocks/action_button.dart';
import '../workout_target_color.dart';
import 'band_metric_tile.dart';
import 'swipe_zone.dart';
import 'workout_band_tile.dart';

/// La largeur de chaque côté de la bande, et le trou laissé à la caméra entre
/// les deux.
///
/// `features` donne les bords réels de l'encoche matérielle, en pixels
/// logiques. Elle ne **sépare** les deux valeurs que si elle est en haut avec
/// de la place de part et d'autre (portrait). En paysage elle est sur un côté :
/// les deux valeurs se partagent alors la largeur en deux moitiés égales, comme
/// sur un écran sans encoche. La prendre pour une séparation laissait à l'une
/// des deux une largeur nulle.
({double start, double left, double gap, double right}) notchSidesFor({
  required double width,
  required double height,
  required List<DisplayFeature> features,
}) {
  var start = 0.0;
  var end = 0.0;

  for (final feature in features) {
    if (feature.type != DisplayFeatureType.cutout) continue;
    final bounds = feature.bounds;
    // Plus bas que la bande : elle ne la gêne pas.
    if (bounds.top >= height) continue;

    if (bounds.left > 0 && bounds.right < width) {
      return (start: 0, left: bounds.left, gap: bounds.width, right: width - bounds.right);
    }
    // Dans un coin, ou sur un bord que la bande recouvre : ce côté-là rentre
    // d'autant, pour que sa valeur ne passe pas sous la caméra.
    if (bounds.left <= 0) {
      start = math.max(start, bounds.right);
    } else {
      end = math.max(end, width - bounds.left);
    }
  }

  final half = (width - start - end) / 2;
  return (start: start, left: half, gap: 0, right: half);
}

/// La bande de l'encoche : jusqu'à une mesure de chaque côté de la caméra
/// selfie, sur l'ancien emplacement de `RadarDistanceBadges` (retiré).
///
/// **Rien par défaut** : contrairement au bandeau du bas, un profil qui n'a
/// jamais touché ce réglage garde une bande invisible — exactement l'état
/// d'aujourd'hui. Branchée dans `RideShellPage` **avant** le cadre d'alerte
/// radar (`RadarFrame`) dans la pile, pour que celui-ci continue de se
/// dessiner par-dessus, comme il le faisait déjà par-dessus le reste de
/// l'écran.
///
/// **Plusieurs jeux, comme le bandeau du bas** ([RideBottomBand]) : un glissé
/// horizontal fait défiler l'un vers l'autre. `SwipeZone` y est branché en
/// `HitTestBehavior.translucent`, pas `opaque` (son défaut) — le tap de cette
/// zone appartient toujours à la page web en dessous, c'est elle qui pilote
/// le rétroéclairage, et `translucent` le laisse passer tout en laissant le
/// glissé horizontal se faire reconnaître pour changer de jeu.
class NotchBand extends StatefulWidget {
  const NotchBand({
    super.key,
    required this.notch,
    required this.sources,
    required this.recorder,
    this.radar,
    this.onSleep,
    this.onMapCommand,
    this.currentButtonSet,
    this.onNextButtonSet,
    this.onVoiceCommand,
    this.onChooseWorkout,
    this.onLeaveRide,
    this.onChooseRoute,
    this.onClearRoute,
  });

  /// Les jeux de la bande, dans l'ordre. Vide (le cas par défaut) laisse la
  /// bande invisible — voir [RidePreset.notch].
  final List<NotchSpec> notch;

  final MetricSources sources;

  /// Pour la case `mark_lap` — même rôle que `RideBottomBand.recorder`.
  final RideRecorder recorder;

  /// Nul quand le profil a coupé le radar — même source que le bandeau du
  /// bas (`RideBottomBand.radar`) et le cadre d'alerte.
  final ValueListenable<RadarView>? radar;

  /// Demander la veille, sur un tap d'un côté réglé sur `sleep` — voir
  /// [SleepControl]. `null` sur un profil sans carte, comme la commande de
  /// la grille : rien à endormir.
  final VoidCallback? onSleep;

  /// Un pas sur la carte (zoom, déplacement, recentrage) — voir
  /// [MapCommandControl]. Nul sur un profil sans carte, comme [onSleep].
  final void Function(MapCommand command)? onMapCommand;

  /// Le set de commandes en cours et le passage au suivant, pour la case
  /// `next_button_set` — voir [ButtonSetControl]. [onNextButtonSet] est nul
  /// avec un seul set ; sans [currentButtonSet], la case reste vide.
  final ValueListenable<ButtonSet>? currentButtonSet;
  final VoidCallback? onNextButtonSet;

  /// Ouvre le micro pour une commande dite, sur un tap de la case
  /// `voice_command` — voir [VoiceCommandControl].
  final VoidCallback? onVoiceCommand;

  /// Ouvre le choix de programme d'entraînement, sur un tap d'un côté réglé
  /// sur `toggle_workout` — voir [ToggleWorkoutControl]. Toujours
  /// utilisable, contrairement à [onSleep] : un programme se démarre aussi
  /// bien sur home-trainer, sans carte.
  final VoidCallback? onChooseWorkout;

  /// Quitter la sortie, sur un tap d'un côté réglé sur `leave_ride` — voir
  /// [LeaveRideControl]. Toujours utilisable, contrairement à [onSleep] :
  /// rentrer a un sens avec ou sans carte.
  final VoidCallback? onLeaveRide;

  /// Changer ou retirer l'itinéraire suivi, sur un tap d'un côté réglé sur
  /// `route` — voir [RouteControl]. Nuls dans un profil sans carte, même
  /// garde que la commande de la grille.
  final VoidCallback? onChooseRoute;
  final VoidCallback? onClearRoute;

  /// Plancher pour les écrans sans encoche : sans lui, la valeur se collerait
  /// au bord. Un peu plus haut que l'ancienne bande `RadarDistanceBadges`
  /// (46) : la bande porte maintenant un fond et plusieurs jeux, elle a
  /// besoin d'un peu plus de présence.
  static const _minHeight = 60.0;

  /// Ce que la bande occupe réellement, encoche matérielle comprise.
  /// `RideShellPage` s'en sert pour republier l'inset du haut vers la page
  /// web (`_publishInsets`) : sans ça, la page croirait la zone obstruée
  /// aussi courte que l'encoche physique, et sur un écran où [_minHeight]
  /// prend le dessus (encoche absente ou plus courte que ce plancher), la
  /// bannière de virage se dessinerait sous la bande plutôt que juste en
  /// dessous.
  static double heightFor(BuildContext context) =>
      // `viewPadding` et non `padding` : en immersif les barres système sont
      // masquées, mais l'encoche, elle, est toujours là.
      math.max(MediaQuery.viewPaddingOf(context).top, _minHeight);

  @override
  State<NotchBand> createState() => _NotchBandState();
}

class _NotchBandState extends State<NotchBand> {
  /// Le jeu affiché. Même logique que `_RideBottomBandState._set` : il ne
  /// suit ni la page, ni rien d'autre que le doigt.
  int _set = 0;

  /// Refermée sur elle-même, comme le bandeau du bas — un bout de liste
  /// voudrait dire « glissé sans effet ».
  void _onSwipe(int direction) => setState(
        () => _set = (_set + direction) % widget.notch.length,
      );

  @override
  void didUpdateWidget(NotchBand oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Même rattrapage que le bandeau du bas : changer de profil en cours de
    // route peut raccourcir la liste.
    if (_set >= widget.notch.length) _set = 0;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.notch.isEmpty) return const SizedBox.shrink();

    final current = widget.notch[_set];

    // Chaque valeur centrée dans l'espace qui lui reste — à gauche ou à
    // droite de la caméra selfie — plutôt que collée au bord de l'écran.
    final (:start, :left, :gap, :right) = notchSidesFor(
      width: MediaQuery.sizeOf(context).width,
      height: NotchBand.heightFor(context),
      features: MediaQuery.displayFeaturesOf(context),
    );

    return SwipeZone(
      behavior: HitTestBehavior.translucent,
      onSwipe: _onSwipe,
      child: Container(
        height: NotchBand.heightFor(context),
        decoration: const BoxDecoration(
          color: Color(0xFF101214),
          border: Border(bottom: BorderSide(color: Colors.white24)),
        ),
        child: Row(
          // Hauteur tendue : une case de mesure doit remplir son côté, pas
          // seulement épouser son chiffre.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (start > 0) SizedBox(width: start),
            SizedBox(width: left, child: _cell(current.left)),
            if (gap > 0) SizedBox(width: gap),
            SizedBox(width: right, child: _cell(current.right)),
          ],
        ),
      ),
    );
  }

  // Une mesure remplit tout son côté (son fond de zone aussi) ; les autres
  // cases restent centrées à leur taille.
  Widget _cell(BandSlot? slot) =>
      slot is BandMetricSlot ? _slot(slot) : Center(child: _slot(slot));

  Widget _slot(BandSlot? slot) {
    if (slot == null) return const SizedBox.shrink();

    return switch (slot) {
      BandMetricSlot(:final metric, :final color, :final gaugeThresholds, :final gaugeThresholdColors) =>
        _metric(metric, color, gaugeThresholds, gaugeThresholdColors),
      BandActionSlot(:final action, :final color) => _action(action, color),
      BandMapSlot(:final command, :final color) => _map(command, color),
      BandMediaSlot(:final command, :final color) => _media(command, color),
      BandBellSlot(:final sound, :final color) =>
        BellControl(mode: BellMode.compact, sound: sound, color: color),
      BandRadarSlot(:final mode, :final color) => _radar(mode, color),
      BandWorkoutSlot(:final mode, :final upcoming, :final color) => _workout(mode, upcoming, color),
      BandMarkLapSlot(:final series, :final label, :final color) => _markLap(series, label, color),
    };
  }

  // Même geste que [MarkLapControl] (`mark_lap_block.dart`) et même garde que
  // `RideBottomBand._markLap` : un tour ne veut rien dire hors
  // enregistrement.
  Widget _markLap(String series, String? label, Color? background) => ListenableBuilder(
        listenable: widget.recorder,
        builder: (context, _) {
          final onTap = widget.recorder.isActive ? () => widget.recorder.markLap(series, label: label) : null;
          final color = onTap == null ? Colors.white24 : DashboardActionButton.contrastOn(background);
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: Material(
              color: background ?? const Color(0xFF1F2226),
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.flag_outlined, color: color, size: 18),
                      const SizedBox(width: 4),
                      Text(
                        // Sans label posé par le site, le nom de la série
                        // reste le repère le plus utile — sauf `'default'`,
                        // qui ne veut rien dire pour le cycliste.
                        label ?? (series == 'default' ? 'Tour' : series),
                        maxLines: 1,
                        style: TextStyle(color: color, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );

  // Pas de `FittedBox` ici, à l'inverse de [_metric] : [RadarBlockView] se
  // met déjà à l'échelle de sa case via [BlockSurface] (`block_card.dart`),
  // comme dans une case de grille — l'ajouter mesurerait deux fois.
  Widget _radar(RadarMode mode, Color? color) =>
      RadarBlockView(radar: widget.radar, mode: mode, color: color);

  Widget _metric(MetricId metric, Color? color, List<double>? gaugeThresholds, List<Color>? gaugeThresholdColors) {
    return ListenableBuilder(
        // Le clignotement hors cible bat au tic de l'enregistreur — ajouté ici
        // pour `power`/`heartRate`/`cadence`, qui n'y sont sinon pas abonnées
        // (cf. `MetricView.build`, même raison).
        listenable: Listenable.merge([
          ...metric.dependencies(widget.sources),
          if (isWorkoutTargetMetric(metric)) widget.sources.recorder,
        ]),
        builder: (context, _) {
          final reading = metric.read(widget.sources, format: metric.bandFormat);
          final activeMilestone = widget.sources.recorder.activeWorkout
              ?.milestoneAt(widget.sources.recorder.workoutElapsed ?? Duration.zero);
          return BandMetricTile(
            value: reading.value,
            label: metric.name,
            zoneKey: reading.zoneKey,
            background: reading.background,
            thresholdColor: workoutTargetColorFor(
                  activeMilestone,
                  metric,
                  reading.numericValue,
                  blinkOn: widget.sources.recorder.workoutTargetBlinkOn,
                ) ??
                bandThresholdColorFor(reading.numericValue, gaugeThresholds, gaugeThresholdColors),
            color: color,
            // Inverse du bandeau du bas : le libellé au-dessus du chiffre.
            labelFirst: true,
            expand: true,
          );
        },
    );
  }

  Widget _map(MapCommand command, Color? color) =>
      MapCommandControl(command: command, onCommand: widget.onMapCommand, color: color);

  Widget _media(MediaCommand command, Color? color) =>
      MediaCommandControl(command: command, color: color);

  Widget _action(BandAction action, Color? color) => switch (action) {
        BandAction.sleep =>
          SleepControl(onSleep: widget.onSleep, mode: SleepMode.compact, color: color),
        BandAction.toggleWorkout => ToggleWorkoutControl(
            recorder: widget.recorder,
            onChooseWorkout: widget.onChooseWorkout,
            mode: ToggleWorkoutMode.compact,
            color: color,
          ),
        BandAction.leaveRide => LeaveRideControl(
            onLeaveRide: widget.onLeaveRide,
            mode: LeaveRideMode.compact,
            color: color,
          ),
        BandAction.route => RouteControl(
            onChooseRoute: widget.onChooseRoute,
            onClearRoute: widget.onClearRoute,
            nav: widget.sources.nav,
            mode: RouteMode.compact,
            color: color,
          ),
        BandAction.togglePause =>
          TogglePauseControl(recorder: widget.recorder, compact: true, color: color),
        BandAction.toggleTorch => TorchCommandControl(color: color),
        BandAction.voiceCommand =>
          VoiceCommandControl(onPressed: widget.onVoiceCommand, color: color),
        BandAction.nextButtonSet => widget.currentButtonSet == null
            ? const SizedBox.shrink()
            : ButtonSetControl(
                current: widget.currentButtonSet!,
                onNext: widget.onNextButtonSet,
                color: color,
              ),
      };

  // Pas de `FittedBox` externe ici, à l'inverse de [_metric] :
  // [WorkoutBandTile] se met déjà à l'échelle elle-même (voir sa note de
  // classe) — un `FittedBox` de plus l'envelopperait pour rien.
  Widget _workout(BandWorkoutMode mode, bool upcoming, Color? color) =>
      WorkoutBandTile(recorder: widget.recorder, mode: mode, upcoming: upcoming, color: color);
}
