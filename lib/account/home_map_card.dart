import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../dashboard/companion_settings_store.dart';
import '../network/data_saver.dart';
import '../ui/map_style_thumb.dart';
import 'map_style_choice.dart';

/// La carte de l'accueil : la position actuelle sur le fond de navigation
/// **choisi** (`CompanionSettingsStore.mapStyle`), pour voir avant de partir ce
/// que la carte donnera. Un tap ouvre le choix du fond (`changeMapStyle`).
///
/// La position est lue **une fois**, sans jamais déclencher la demande
/// d'autorisation : l'accueil n'a pas à interrompre l'ouverture de l'appli
/// pour ça, c'est l'enregistrement qui la demande. Sans autorisation, sans
/// localisation ou sans position connue, la carte se centre sur Berne et le
/// dit. Non interactive, comme `RideTrackMap` : elle vit dans une page qui
/// défile.
class HomeMapCard extends StatefulWidget {
  const HomeMapCard({
    super.key,
    required this.settings,
    required this.dataSaver,
    required this.saving,
    required this.onBusy,
  });

  final CompanionSettingsStore settings;
  final DataSaverStore dataSaver;
  final bool saving;
  final ValueChanged<bool> onBusy;

  @override
  State<HomeMapCard> createState() => _HomeMapCardState();
}

class _HomeMapCardState extends State<HomeMapCard> {
  static const _bern = ll.LatLng(46.948, 7.447);

  ll.LatLng? _here;
  var _resolved = false;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    ll.LatLng? found;
    try {
      final permission = await Geolocator.checkPermission();
      final granted =
          permission == LocationPermission.whileInUse || permission == LocationPermission.always;
      if (granted && await Geolocator.isLocationServiceEnabled()) {
        final p = await Geolocator.getLastKnownPosition() ??
            await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: Duration(seconds: 8),
              ),
            );
        found = ll.LatLng(p.latitude, p.longitude);
      }
    } catch (_) {
      // Pas de position : la carte reste sur Berne, et le dit.
    }
    if (!mounted) return;
    setState(() {
      _here = found;
      _resolved = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.settings, widget.dataSaver]),
      builder: (context, _) {
        final styleId = widget.settings.mapStyle;
        final source = styleId == null ? null : mapStyleTileSource(styleId);
        final center = _here ?? _bern;
        final offline = widget.dataSaver.enabled;

        final Widget map;
        if (source == null || offline || !_resolved) {
          map = ColoredBox(
            color: const Color(0xFF2A2E33),
            child: Center(
              child: Text(
                offline
                    ? 'Économie de données : carte coupée'
                    : styleId == null
                        ? 'Fond pas encore reçu du site'
                        : !_resolved
                            ? ''
                            : 'Pas d\'aperçu pour ce fond',
                style: const TextStyle(color: Colors.white54),
              ),
            ),
          );
        } else {
          map = FlutterMap(
            // Une clé par fond : changer de fond reconstruit la carte plutôt que de
            // garder des tuiles de l'ancien.
            key: ValueKey(styleId),
            options: MapOptions(
              initialCenter: center,
              initialZoom: 13,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
            ),
            children: [
              TileLayer(
                urlTemplate: source.template,
                userAgentPackageName: 'ch.logicraft.sports.companion',
                // Une copie **modifiable** : le fournisseur y ajoute son propre `User-Agent`,
                // et une table constante (ou celle, partagée, de `mapStyleTileSource`) lève
                // « Cannot modify unmodifiable map ».
                tileProvider: NetworkTileProvider(headers: {...?source.headers}),
              ),
              if (_here != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _here!,
                      width: 22,
                      height: 22,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF4285F4),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          );
        }

        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.saving
                ? null
                : () => changeMapStyle(context, widget.settings, onBusy: widget.onBusy),
            child: SizedBox(
              height: 110,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(child: map),
                  if (_resolved && _here == null)
                    const Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.all(Radius.circular(6)),
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            child: Text('Position inconnue',
                                style: TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                        ),
                      ),
                    ),
                  // Le nom du fond en bandeau sur la carte : une ligne de moins qu'un
                  // `ListTile` dessous, pour que la page reste sans ascenseur.
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.65),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        children: [
                          const Icon(Icons.map_outlined, size: 18, color: Colors.white70),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              mapStyleLabel(widget.settings),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                            ),
                          ),
                          widget.saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.chevron_right, size: 20, color: Colors.white70),
                        ],
                      ),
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
