/// Regroupement des fonds de carte par pays, et pays où se trouve le cycliste.
///
/// Fac-similé de `MAP_STYLES` / `MAP_STYLE_GROUP_BBOX` / `SWISS_OUTLINE`
/// (`app/javascript/mapStyles.ts`, dépôt du site) recopiés à la main : à suivre
/// quand le site ajoute un fond ou change une emprise. Un fond inconnu ici
/// (site plus récent que l'appli) tombe dans `world`, donc reste proposé.
enum MapStyleGroup {
  world('Monde', null),
  swiss('Suisse et alentours', (lat: 46.948, lng: 7.447)),
  france('France', (lat: 45.764, lng: 4.836)),
  austria('Autriche', (lat: 47.269, lng: 11.404)),
  germany('Allemagne', (lat: 48.137, lng: 11.575));

  const MapStyleGroup(this.label, this.showcase);

  final String label;

  /// Une ville où ce groupe a certainement des tuiles, pour l'aperçu d'un
  /// cycliste hors de sa couverture. `null` pour le monde (partout).
  final ({double lat, double lng})? showcase;
}

const _groupOfStyle = <String, MapStyleGroup>{
  'swissgrau': MapStyleGroup.swiss,
  'swisstopo': MapStyleGroup.swiss,
  'swissimage': MapStyleGroup.swiss,
  'ignplan': MapStyleGroup.france,
  'ignortho': MapStyleGroup.france,
  'atbasemap': MapStyleGroup.austria,
  'atgrau': MapStyleGroup.austria,
  'atortho': MapStyleGroup.austria,
  'debasemap': MapStyleGroup.germany,
  'degrau': MapStyleGroup.germany,
};

MapStyleGroup mapStyleGroupOf(String styleId) => _groupOfStyle[styleId] ?? MapStyleGroup.world;

// Contour grossier de la Suisse (lng, lat) — `SWISS_OUTLINE` côté site : une bbox
// engloutirait la Haute-Savoie, le Haut-Rhin, le sud de l'Allemagne…
const _swissOutline = <(double, double)>[
  (5.95, 46.12), (6.10, 46.38), (6.30, 46.62), (6.45, 46.85), (6.75, 47.08),
  (6.95, 47.30), (7.05, 47.52), (7.60, 47.62), (8.40, 47.68), (8.65, 47.82),
  (9.20, 47.72), (9.55, 47.55), (9.60, 47.20), (9.65, 46.90), (10.10, 46.85),
  (10.55, 46.95), (10.55, 46.55), (10.20, 46.20), (9.40, 46.30), (9.20, 45.80),
  (8.70, 45.90), (8.40, 46.10), (7.70, 45.90), (7.10, 45.85), (6.88, 46.05),
  (6.80, 46.20), (6.82, 46.38), (6.50, 46.44), (6.25, 46.30), (6.28, 46.17),
  (6.15, 46.12),
];

bool _inPolygon(double lng, double lat) {
  var inside = false;
  for (var i = 0, j = _swissOutline.length - 1; i < _swissOutline.length; j = i++) {
    final (xi, yi) = _swissOutline[i];
    final (xj, yj) = _swissOutline[j];
    if ((yi > lat) != (yj > lat) && lng < (xj - xi) * (lat - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}

bool _inBox(double lng, double lat, double w, double s, double e, double n) =>
    lng >= w && lng <= e && lat >= s && lat <= n;

/// Le groupe régional où tombe la position, `world` ailleurs. La Suisse passe
/// avant la France et l'Allemagne : leurs rectangles la recouvrent.
MapStyleGroup mapStyleGroupAt(double lat, double lng) {
  if (_inPolygon(lng, lat)) return MapStyleGroup.swiss;
  if (_inBox(lng, lat, 9.4, 46.3, 17.3, 49.1)) return MapStyleGroup.austria;
  if (_inBox(lng, lat, 5.8, 47.2, 15.1, 55.1)) return MapStyleGroup.germany;
  if (_inBox(lng, lat, -5.2, 41.2, 7.1, 51.2) || _inBox(lng, lat, 6.7, 47.55, 8.3, 49.2)) {
    return MapStyleGroup.france;
  }
  return MapStyleGroup.world;
}

/// Où dessiner l'aperçu de [styleId] : sur le cycliste si ce fond le couvre
/// (monde, ou son propre pays), sinon sur la ville témoin du fond — sans quoi
/// un fond IGN, vu de Suisse, n'afficherait qu'une tuile vide.
({double lat, double lng}) mapStylePreviewPoint(
  String styleId,
  ({double lat, double lng})? at,
) {
  final group = mapStyleGroupOf(styleId);
  if (group == MapStyleGroup.world) return at ?? MapStyleGroup.swiss.showcase!;
  if (at != null && mapStyleGroupAt(at.lat, at.lng) == group) return at;
  return group.showcase!;
}
