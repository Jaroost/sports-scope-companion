import 'package:flutter/material.dart';

import '../weather/rainviewer_client.dart';
import 'map_style_groups.dart';

/// Le fond « Standard » (`liberty`) est vectoriel : sans tuile image, on
/// l'approche par la tuile OSM standard, de même données et de même esprit.
/// C'est un aperçu, pas un rendu fidèle. La politique d'usage d'OSM exige un
/// `User-Agent` identifiable (les clients anonymes sont bloqués) : il est posé
/// ici, et ne sert qu'à cette tuile par vignette — jamais de rafale.
const _osmApproximation = {'liberty'};
const _osmTile = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _osmHeaders = {'User-Agent': 'SportsScopeCompanion/1.0 (map style preview)'};

/// Gabarit de tuiles (et en-têtes) pour dessiner [styleId], ou `null` si on ne
/// sait pas (style vectoriel inconnu). Partagé par les vignettes et la carte de
/// l'accueil, pour qu'un fond s'y voie de la même façon.
({String template, Map<String, String>? headers})? mapStyleTileSource(String styleId) {
  if (_osmApproximation.contains(styleId)) return (template: _osmTile, headers: _osmHeaders);
  if (!basemapHasRaster(styleId)) return null;
  return (template: basemapTileUrlTemplate(styleId).replaceAll('{s}', 'a'), headers: null);
}

/// Aperçu d'un fond de carte : la tuile Web Mercator qui contient [lat]/[lng],
/// à [zoom], rognée au centre de la vignette.
///
/// Une seule tuile par fond (256 px, quelques ko), pas un rendu MapLibre : la
/// vignette sert à reconnaître un fond d'un coup d'œil, pas à le lire. Un
/// style vectoriel (sans gabarit raster — voir [basemapHasRaster] ; `liberty` est approché par OSM),
/// une tuile absente (hors couverture du fond) ou une erreur réseau montrent
/// le même repli — une icône de carte sur fond neutre — pour que l'absence
/// d'aperçu ne se lise jamais comme un bogue d'affichage.
class MapStyleThumb extends StatelessWidget {
  const MapStyleThumb({
    super.key,
    required this.styleId,
    this.at,
    this.zoom = 12,
  });

  final String styleId;

  /// Position du cycliste ; l'aperçu s'y centre si le fond la couvre, sinon sur
  /// une ville de son pays (voir [mapStylePreviewPoint]).
  final ({double lat, double lng})? at;
  final int zoom;

  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: Color(0xFF2A2E33),
      child: Center(child: Icon(Icons.map_outlined, color: Colors.white38)),
    );
    final source = mapStyleTileSource(styleId);
    if (source == null) return fallback;

    final point = mapStylePreviewPoint(styleId, at);
    final x = lonToTileX(point.lng, zoom).floor();
    final y = latToTileY(point.lat, zoom).floor();
    return Image.network(
      source.template
          .replaceAll('{z}', '$zoom')
          .replaceAll('{x}', '$x')
          .replaceAll('{y}', '$y'),
      headers: source.headers,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) => progress == null ? child : fallback,
      errorBuilder: (context, error, stack) => fallback,
    );
  }
}
