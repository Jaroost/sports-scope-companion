import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import '../../dashboard/dashboard_block.dart' show LiveInfoBlock, LiveInfoKind, LiveInfoMode;
import '../../dashboard/metric_id.dart';
import '../../ui/formats.dart';
import '../mountain_data.dart';
import '../nav_state.dart';
import '../tour_day.dart';
import '../workout_target_color.dart';
import 'block_card.dart';

/// Les cartes « quelques lignes de texte » du vélo et du ski : cible d'entraînement, allure
/// de col, montée et bilan de rando, pente, avalanche, piste et record. Voir
/// [LiveInfoBlock] et [LiveInfoKind].
class LiveInfoCard extends StatefulWidget {
  const LiveInfoCard({super.key, required this.block, required this.sources, this.climb});

  final LiveInfoBlock block;
  final MetricSources sources;

  /// Le col simulé de la page d'essai, sinon celui des sources.
  final NavClimb? climb;

  @override
  State<LiveInfoCard> createState() => _LiveInfoCardState();
}

typedef _Content = ({String title, List<String> lines, Color? background});

class _LiveInfoCardState extends State<LiveInfoCard> {
  /// Les données périment même quand rien n'arrive : un tic suffit à les effacer.
  Timer? _tick;

  /// Puissance des 30 dernières secondes, pour l'allure de col.
  final _power = Queue<int>();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final watts = widget.sources.hub.latestPower.value;
      if (watts != null) {
        _power.add(watts);
        if (_power.length > 30) _power.removeFirst();
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  MetricSources get _sources => widget.sources;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([
          _sources.recorder,
          _sources.hub.latestPower,
          _sources.hub.latestHeartRate,
          ?_sources.tour,
          ?_sources.slope,
          ?_sources.avalanche,
          ?_sources.piste,
          ?_sources.ski,
          ?_sources.climb,
          ?_sources.routeClimbs,
        ]),
        builder: (context, _) {
          final content = _content(DateTime.now());
          return BlockCard(
            title: content.title,
            lines: content.lines,
            color: widget.block.color ?? content.background,
            textColor: widget.block.textColor,
          );
        },
      );

  _Content _content(DateTime now) => switch (widget.block.info) {
        LiveInfoKind.workoutTarget => _workoutTarget(),
        LiveInfoKind.climbPacing => _climbPacing(),
        LiveInfoKind.tourClimb => _tourClimb(now),
        LiveInfoKind.tourSummary => _tourSummary(),
        LiveInfoKind.tourSlope => _slope(now),
        LiveInfoKind.avalanche => _avalanche(now),
        LiveInfoKind.skiPiste => _piste(now),
        LiveInfoKind.skiRecord => _record(),
      };

  static _Content _plain(String title, List<String> lines, [Color? background]) =>
      (title: title, lines: lines, background: background);

  _Content _workoutTarget() {
    const title = 'Cible';
    final program = _sources.recorder.activeWorkout;
    final elapsed = _sources.recorder.workoutElapsed;
    final step = program != null && elapsed != null ? program.milestoneAt(elapsed) : null;
    if (step == null) return _plain(title, const ['Aucun entraînement.']);

    final blink = _sources.recorder.workoutTargetBlinkOn;
    final power = _sources.hub.latestPower.value;
    final heart = _sources.hub.latestHeartRate.value;
    final rows = <(String, Color?)>[];
    void row(MetricId metric, int? value, String unit, double? min, double? max, double? target) {
      final range = targetRangeLabel(min, max, target);
      if (range == null) return;
      rows.add((
        '${value ?? '—'} $unit · $range',
        workoutTargetColorFor(step, metric, value?.toDouble(), blinkOn: blink),
      ));
    }

    row(MetricId.power, power, 'W', step.minPower, step.maxPower, step.targetPower);
    row(MetricId.heartRate, heart, 'bpm', step.minHeartRate, step.maxHeartRate, step.targetHeartRate);
    if (rows.isEmpty) return _plain(title, const ['Pas de cible sur ce tronçon.']);
    final shown = widget.block.mode == LiveInfoMode.compact ? rows.take(1).toList() : rows;
    // La couleur suit la première cible : la puissance quand le tronçon en a une.
    return _plain(title, [for (final (line, _) in shown) line], shown.first.$2);
  }

  _Content _climbPacing() {
    const title = 'Allure de col';
    final climbs = _sources.routeClimbs;
    if (climbs == null) return _plain(title, const ['Carte requise dans le profil.']);
    final current = widget.climb ?? _sources.climb?.value;
    if (current == null) return _plain(title, const ['Aucun col en cours.']);
    final target = climbs.value?.climbs.where((c) => c.id == current.id).firstOrNull;
    final watts = target?.targetW;
    final seconds = target?.targetS;
    if (watts == null || seconds == null) return _plain(title, const ['Pas de cible : FTP et poids requis.']);

    final average = _power.isEmpty ? null : _power.reduce((a, b) => a + b) / _power.length;
    final left = seconds * (1 - current.ratio.clamp(0.0, 1.0));
    // À une autre puissance que prévu, le temps restant s'ajuste en proportion inverse.
    final adjusted = average == null || average < watts * 0.4 ? left : left * watts / average;
    return _plain(title, [
      '${average?.round() ?? '—'} W / $watts W',
      'Sommet dans ${formatDuration(Duration(seconds: adjusted.round()))}',
    ]);
  }

  _Content _tourClimb(DateTime now) {
    const title = 'Montée';
    final day = _sources.tour?.value;
    final lines = <String>[
      if (day == null || !day.climbing)
        'Pas de montée en cours.'
      else
        '+${day.legGainM} m · ${day.vam == null ? '—' : '${day.vam} m/h'}',
    ];
    final profile = _sources.routeProfile?.value;
    final nav = _sources.nav?.value;
    if (profile != null && profile.isUsable && nav != null && nav.onRoute && !nav.isStale(now)) {
      final summit = nextSummit(profile, profile.totalDistM - nav.remainingM);
      if (summit != null) {
        lines.add('Reste +${summit.gainM} m · ${formatDuration(timeToSummit(summit, day?.vam))}');
      }
    }
    return _plain(title, lines);
  }

  _Content _tourSummary() {
    const title = 'Montées et transitions';
    final day = _sources.tour?.value;
    if (day == null) return _plain(title, const ['—']);
    String time(int seconds) => formatDuration(Duration(seconds: seconds));
    return _plain(title, [
      '${day.ascents} montée${day.ascents > 1 ? 's' : ''} · +${day.gainM} m',
      'Montée ${time(day.upS)} · Descente ${time(day.downS)}',
      'Transitions ${time(day.transitionS)} · Pauses ${time(day.pauseS)}',
    ]);
  }

  _Content _slope(DateTime now) {
    const title = 'Pente';
    final source = _sources.slope;
    if (source == null) return _plain(title, const ['Carte requise dans le profil.']);
    final slope = source.value;
    if (slope == null || slope.isStale(now)) return _plain(title, const ['—']);
    return _plain(
      title,
      ['${slope.slopeDeg}° · ${aspectLabel(aspectOf(slope.aspectDeg))}', '${slope.altitudeM} m'],
      slope.slopeDeg >= 30 ? const Color(0xFFB3261E) : null,
    );
  }

  /// Couleurs de l'échelle européenne de danger.
  static const _dangerColors = [
    Color(0xFFCCFF66),
    Color(0xFFFFFF00),
    Color(0xFFFF9900),
    Color(0xFFFF0000),
    Color(0xFF800000),
  ];
  static const _dangerNames = ['Faible', 'Limité', 'Marqué', 'Fort', 'Très fort'];

  _Content _avalanche(DateTime now) {
    const title = 'Avalanche SLF';
    final source = _sources.avalanche;
    if (source == null) return _plain(title, const ['Carte requise dans le profil.']);
    final bulletin = source.value;
    if (bulletin == null) return _plain(title, const ['—']);
    if (!bulletin.covered) return _plain(title, const ['Pas de bulletin ici.']);
    if (bulletin.isExpired(now)) return _plain(title, const ['Bulletin périmé.']);

    final level = bulletin.level!;
    final sign = switch (bulletin.subdivision) { 'plus' => '+', 'minus' => '-', 'neutral' => '=', _ => '' };
    final lines = ['$level$sign ${_dangerNames[level - 1]}'];

    final aspects = {for (final p in bulletin.problems) ...p.aspects};
    final above = [for (final p in bulletin.problems) ?p.aboveM];
    if (aspects.isNotEmpty) {
      final where = aspects.length >= 8 ? 'Toutes expos.' : aspects.map(aspectLabel).join(' ');
      lines.add(above.isEmpty ? where : '$where · > ${above.reduce((a, b) => a < b ? a : b)} m');
    }
    // On signale quand la position est concernée ; jamais l'inverse, qui se lirait « sûr ».
    final slope = _sources.slope?.value;
    if (slope != null && !slope.isStale(now)) {
      final aspect = aspectOf(slope.aspectDeg);
      if (bulletin.problems.any((p) => p.aspects.contains(aspect) && p.coversAltitude(slope.altitudeM))) {
        lines.add('⚠ Ton versant ${aspectLabel(aspect)} est cité');
      }
    }
    return _plain(title, lines, _dangerColors[level - 1]);
  }

  static const _difficulties = {
    'novice': ('Verte', Color(0xFF198754)),
    'easy': ('Bleue', Color(0xFF0D6EFD)),
    'intermediate': ('Rouge', Color(0xFFDC3545)),
    'advanced': ('Noire', Color(0xFF212529)),
    'expert': ('Noire', Color(0xFF212529)),
    'extreme': ('Noire', Color(0xFF212529)),
    'freeride': ('Jaune', Color(0xFFFFC107)),
  };

  _Content _piste(DateTime now) {
    const title = 'Piste';
    final source = _sources.piste;
    if (source == null) return _plain(title, const ['Carte requise dans le profil.']);
    final piste = source.value;
    if (piste == null || piste.isStale(now)) return _plain(title, const ['—']);
    if (!piste.onPiste) return _plain(title, const ['Hors piste']);
    final difficulty = _difficulties[piste.difficulty];
    final left = [
      if (piste.dropM != null) '${piste.dropM} m D−',
      if (piste.distM != null) formatDistanceKm(piste.distM!.toDouble()),
    ];
    return _plain(
      title,
      [
        [?piste.name, ?difficulty?.$1].join(' · '),
        if (left.isNotEmpty) 'Reste ${left.join(' · ')}',
      ],
      difficulty?.$2,
    );
  }

  _Content _record() {
    const title = 'Record';
    final source = _sources.ski;
    if (source == null) return _plain(title, const ['Carte requise dans le profil.']);
    final record = source.value?.record;
    if (record == null) return _plain(title, const ['Pas encore de référence.']);
    String time(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    final delta = record.durationS - record.bestS;
    return _plain(title, [
      'Descente ${record.run} : ${time(record.durationS)}',
      // Une descente avec arrêt ne se compare pas au chrono.
      if (record.pausedS > 0)
        'Avec pause · record ${time(record.bestS)}'
      else
        '${delta < 0 ? '−' : '+'}${time(delta.abs())} sur ${time(record.bestS)}',
    ]);
  }
}

/// La plage visée, « 230–260 », « ≥ 230 », « ≤ 260 » ou la cible seule ; nulle sans rien.
@visibleForTesting
String? targetRangeLabel(double? min, double? max, double? target) {
  if (min != null && max != null) return '${min.round()}–${max.round()}';
  if (min != null) return '≥ ${min.round()}';
  if (max != null) return '≤ ${max.round()}';
  return target == null ? null : '${target.round()}';
}
