import 'package:flutter/material.dart';

import 'full_screen_dialog.dart';
import 'map_style_groups.dart';
import 'map_style_thumb.dart';

/// Choix du fond de carte de navigation, en vignettes, dans une dialogue plein
/// écran (comme « Naviguer » et « Entraînement », `showFullScreenDialog`).
///
/// Partagée entre les endroits où on peut le changer — `CompanionSettingsPage`
/// (avant de partir, écrit le compte par `MapStyleWrite`), le menu d'une page
/// de sortie et le bloc `map_style` (`RideShellPage`, en roulant, écrit la page
/// en direct par `NavigationWebController.setMapStyle`) — pour que ce soit la
/// même boîte plutôt que plusieurs qui divergent avec le temps. Ce qu'on fait
/// du choix reste à la charge de l'appelant, cette boîte ne fait que le
/// recueillir.
///
/// [at] : où centrer les aperçus (la position du cycliste) ; `null` →
/// la Suisse.
Future<String?> pickMapStyle(
  BuildContext context, {
  required List<({String id, String label})> styles,
  required String? current,
  ({double lat, double lng})? at,
}) {
  // Pays de la position d'abord, puis le monde, puis les autres pays.
  final here = at == null ? null : mapStyleGroupAt(at.lat, at.lng);
  final byGroup = <MapStyleGroup, List<({String id, String label})>>{};
  for (final style in styles) {
    (byGroup[mapStyleGroupOf(style.id)] ??= []).add(style);
  }
  final groups = [
    if (here != null && here != MapStyleGroup.world && byGroup.containsKey(here)) here,
    for (final g in MapStyleGroup.values)
      if (g != here && byGroup.containsKey(g)) g,
  ];
  // `values` met le monde en tête ; avec un pays courant, il passe juste après lui.
  if (groups.contains(MapStyleGroup.world) && here != null && here != MapStyleGroup.world) {
    groups
      ..remove(MapStyleGroup.world)
      ..insert(1, MapStyleGroup.world);
  }
  return showFullScreenDialog<String>(
    context,
    title: 'Fond de carte de navigation',
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final group in groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Text(
                group == here ? '${group.label} · ici' : group.label,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white70),
              ),
            ),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.3,
              children: [
                for (final style in byGroup[group]!)
                  _StyleTile(
                    style: style,
                    selected: style.id == current,
                    at: at,
                    onTap: () => Navigator.of(context).pop(style.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

class _StyleTile extends StatelessWidget {
  const _StyleTile({
    required this.style,
    required this.selected,
    required this.at,
    required this.onTap,
  });

  final ({String id, String label}) style;
  final bool selected;
  final ({double lat, double lng})? at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: style.label,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? accent : Colors.white24, width: selected ? 3 : 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(selected ? 9 : 11),
            child: Stack(
              fit: StackFit.expand,
              children: [
                MapStyleThumb(styleId: style.id, at: at),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    color: Colors.black.withValues(alpha: 0.65),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        if (selected) Icon(Icons.check_circle, size: 16, color: accent),
                        if (selected) const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            style.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
