import 'package:flutter/material.dart';
import '../../ui/zone_colors.dart';

import '../../dashboard/dashboard_block.dart';
import '../../recording/ride_recorder.dart';
import '../../ui/map_style_thumb.dart';
import 'block_card.dart';

/// Choisir le fond de la carte de navigation, depuis une page.
///
/// Montre le fond **actuel** en aperçu (la tuile sous la position du cycliste)
/// et son nom ; un tap ouvre le même choix en vignettes que « Fond de carte »
/// du menu ⋮ (`RideShellPage._pickMapStyle`, `pickMapStyle`). Désactivé — pas
/// masqué — sans carte dans le profil : il n'y a alors aucune page web à
/// restyler (même règle que [onMapStyle] côté `DashboardPage`).
class MapStyleControl extends StatelessWidget {
  const MapStyleControl({
    super.key,
    required this.onMapStyle,
    required this.recorder,
    required this.styleId,
    required this.label,
    this.mode = MapStyleMode.full,
    this.color,
    this.textColor,
  });

  final VoidCallback? onMapStyle;
  final RideRecorder recorder;

  /// `CompanionSettingsStore.mapStyle` ; `null` tant qu'aucun document reçu.
  final String? styleId;

  /// Libellé déjà traduit par le site (`mapStyleLabel`), vide si inconnu.
  final String label;
  final MapStyleMode mode;
  final Color? color;
  final Color? textColor;

  // Taille naturelle : `ScaleToFit` la ramène à la case, jamais d'élément retiré.
  static const _thumbW = 168.0;
  static const _thumbH = 104.0;
  static const _compactSide = 84.0;

  @override
  Widget build(BuildContext context) {
    final compact = mode == MapStyleMode.compact;
    final enabled = onMapStyle != null;
    final fg = textColor ?? (color == null ? Colors.white : foregroundOf(color!));

    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) {
        final fix = recorder.lastFix;
        final thumb = ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: compact ? _compactSide : _thumbW,
            height: compact ? _compactSide : _thumbH,
            child: Opacity(
              opacity: enabled ? 1 : 0.4,
              child: styleId == null
                  ? const ColoredBox(
                      color: Color(0xFF2A2E33),
                      child: Center(child: Icon(Icons.map_outlined, color: Colors.white38)),
                    )
                  : MapStyleThumb(
                      styleId: styleId!,
                      at: fix == null ? null : (lat: fix.lat, lng: fix.lng),
                    ),
            ),
          ),
        );

        return BlockSurface(
          background: color,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onMapStyle,
            child: Semantics(
              button: true,
              enabled: enabled,
              label: 'Fond de carte${label.isEmpty ? '' : ' : $label'}',
              child: compact
                  ? thumb
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        thumb,
                        const SizedBox(height: 6),
                        SizedBox(
                          width: _thumbW,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.layers_outlined, size: 16, color: fg.withValues(alpha: 0.7)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  label.isEmpty ? 'Fond de carte' : label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: fg, fontSize: 15),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}
