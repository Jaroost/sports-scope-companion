import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../ui/zone_colors.dart';

import '../../ui/formats.dart';
import '../nav_state.dart';
import '../route_sun.dart';
import 'block_card.dart';

/// Soleil et ombre sur les prochains kilomètres du tracé — voir `SunAheadBlock`.
///
/// Une bande d'exposition (mêmes couleurs que le mode « soleil » du créateur
/// du site, recopiées à la main) et une phrase : ce qui change et où. Le
/// calcul (relief, forêts, heure de passage) est celui du site ; ici, on ne
/// fait que découper la fenêtre devant la position.
class SunAheadCard extends StatelessWidget {
  const SunAheadCard({
    super.key,
    required this.sun,
    required this.nav,
    this.color,
    this.textColor,
  });

  final ValueListenable<RouteSunAhead?>? sun;
  final ValueListenable<NavState?>? nav;
  final Color? color;
  final Color? textColor;

  static const _title = 'Soleil à venir';

  /// La distance regardée devant soi. Assez pour voir arriver une forêt ou un
  /// versant à l'ombre, pas plus loin que ce que l'allure du moment rend sûr.
  static const _lookAheadM = 10000.0;

  /// Au-delà, l'heure de passage supposée a trop dérivé (allure, arrêts) :
  /// mieux vaut ne rien dire que dire faux. Le site recalcule bien avant.
  static const _maxAge = Duration(minutes: 25);

  static const colors = {
    SunExposure.sun: Color(0xFFF5B301),
    SunExposure.forest: Color(0xFF2E7D32),
    SunExposure.shade: Color(0xFF4F6D8A),
    SunExposure.night: Color(0xFF2B2D42),
    SunExposure.unknown: Color(0xFF9CA3AF),
  };

  static String _label(SunExposure e) => switch (e) {
        SunExposure.sun => 'au soleil',
        SunExposure.forest => 'sous les arbres',
        SunExposure.shade => 'à l\'ombre',
        SunExposure.night => 'de nuit',
        SunExposure.unknown => 'inconnu',
      };

  @override
  Widget build(BuildContext context) {
    final sunSource = sun;
    final navSource = nav;
    if (sunSource == null || navSource == null) {
      return BlockCard(
        title: _title,
        lines: const ['Aucun tracé suivi.'],
        color: color,
        textColor: textColor,
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([sunSource, navSource]),
      builder: (context, _) {
        final data = sunSource.value;
        final state = navSource.value;
        if (data == null ||
            state == null ||
            !state.onRoute ||
            state.isStale(DateTime.now()) ||
            DateTime.now().difference(data.computedAt) > _maxAge) {
          return BlockCard(
            title: _title,
            lines: const ['—'],
            color: color,
            textColor: textColor,
          );
        }

        final hereM = data.totalM - state.remainingM;
        final windowM = _lookAheadM < state.remainingM ? _lookAheadM : state.remainingM;
        final segments = data.window(hereM, windowM);
        final known = segments.fold<double>(0, (sum, s) => sum + s.$2);
        if (segments.isEmpty || known <= 0) {
          return BlockCard(
            title: _title,
            lines: const ['—'],
            color: color,
            textColor: textColor,
          );
        }

        return BlockSurface(
          background: color,
          child: _Body(
            segments: segments,
            known: known,
            color: color,
            textColor: textColor,
          ),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.segments, required this.known, this.color, this.textColor});

  final List<(SunExposure, double)> segments;
  final double known;
  final Color? color;
  final Color? textColor;

  /// La phrase du bas : la première bascule d'exposition devant, sinon « tout
  /// pareil sur la fenêtre ».
  String get _summary {
    final first = segments.first;
    if (segments.length == 1) {
      return '${_cap(SunAheadCard._label(first.$1))} sur ${formatDistanceKm(known)}';
    }
    final next = segments[1];
    return '${_cap(SunAheadCard._label(first.$1))} · ${SunAheadCard._label(next.$1)} '
        'dans ${formatDistanceKm(first.$2)}';
  }

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final ink = textColor ?? (color == null ? Colors.white : foregroundOf(color!));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          SunAheadCard._title,
          style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 16),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 260,
          height: 22,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Row(
              children: [
                for (final (exposure, lengthM) in segments)
                  Expanded(
                    // La longueur réelle en poids : un tronçon de 200 m reste
                    // visible sans que la bande ne le grossisse.
                    flex: (lengthM / known * 1000).round().clamp(1, 1000),
                    child: ColoredBox(color: SunAheadCard.colors[exposure]!),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _summary,
          maxLines: 1,
          style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
