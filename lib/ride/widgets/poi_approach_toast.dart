import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../poi_approach.dart';
import '../poi_categories.dart';

/// Le toast qui annonce un POI à portée — voir `RideShellPage._onPoiArrival`,
/// qui l'affiche quelques secondes puis l'efface.
///
/// Même forme que `LapStartedToast` (bandeau en bas, rien à fermer), mais en
/// haut de l'écran : le bas est déjà pris par le bandeau de mesures et, sur la
/// carte, par la notification POI de la page web. Pure information, aucun
/// geste : il ne vole rien au glissé de page. En veille, c'est la coquille qui
/// rallume l'écran le temps qu'il reste affiché.
class PoiApproachToast extends StatelessWidget {
  const PoiApproachToast({super.key, required this.arrival});

  final PoiArrival arrival;

  @override
  Widget build(BuildContext context) {
    final category = poiCategoryForType(arrival.poi.type);
    // Arrondi à la dizaine : au mètre près, le chiffre serait déjà faux le temps
    // de le lire.
    final meters = (arrival.distanceM / 10).round() * 10;
    return IgnorePointer(
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: const EdgeInsets.only(top: 8, left: 16, right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
              // La couleur de catégorie en liseré : on reconnaît un point d'eau
              // avant d'avoir lu son nom, comme sur la carte du site.
              border: Border.all(color: category.color, width: 2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FaIcon(category.icon, color: category.color, size: 20),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    arrival.poi.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$meters m',
                  style: const TextStyle(color: Colors.white70, fontSize: 15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
