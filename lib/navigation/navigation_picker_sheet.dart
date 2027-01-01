import 'package:flutter/material.dart';

import '../dashboard/companion_settings_store.dart';
import '../ui/formats.dart';
import 'nav_session.dart';
import 'offline_background_download.dart';
import 'navigation_target.dart';
import 'route_catalog_fetch.dart';
import 'route_catalog_store.dart';
import 'route_preview.dart';
import 'route_summary.dart';

/// Ce qu'on navigue : un itinéraire du compte, ou rien.
///
/// La feuille **rend une cible** et n'ouvre rien elle-même : ouvrir la
/// navigation demande une permission et peut poser la question de
/// l'enregistrement, deux choses qui n'ont pas leur place dans un sélecteur.
///
/// La liste s'affiche depuis le cache **avant** que le réseau ait répondu. C'est
/// délibéré : le moment où l'on choisit un tracé est le départ, c'est-à-dire
/// souvent un parking de col sans 4G. Attendre le site donnerait une feuille
/// vide deux secondes à chaque fois, et rien du tout là où ça compte.
class NavigationPickerSheet extends StatefulWidget {
  const NavigationPickerSheet({
    super.key,
    required this.catalog,
    this.settings,
    this.simulate = false,
    this.simulateFree = false,
    this.fetch = const RouteCatalogFetch(),
  });

  /// Rejouer l'itinéraire choisi comme faux GPS — voir [NavigationTarget.simulate].
  /// Réglé dans l'onglet Réglages de l'accueil, non mémorisé : on ne veut pas
  /// partir en simulation par mégarde le jour où l'on roule pour de vrai.
  final bool simulate;

  /// Avec [simulate] : le faux GPS suit le tracé même en navigation libre.
  final bool simulateFree;

  final RouteCatalogStore catalog;

  /// Les profils de sortie. Sert à deux choses : savoir si le profil actuel a
  /// une carte — un profil de home-trainer réduit la feuille au seul départ —
  /// et **rappeler en tête quel profil va partir**, avec de quoi en changer si
  /// ce n'est pas le bon vélo. Le geste reste possible depuis l'accueil, mais
  /// c'est ici qu'on s'en souvient : au moment où l'on lance la navigation, pas
  /// deux écrans plus tôt.
  ///
  /// Facultatif : nul dans les tests.
  final CompanionSettingsStore? settings;

  final RouteCatalogFetch fetch;

  @override
  State<NavigationPickerSheet> createState() => _NavigationPickerSheetState();
}

class _NavigationPickerSheetState extends State<NavigationPickerSheet> {
  /// `null` tant que le site n'a pas répondu. Ne dit rien de ce qui est affiché
  /// — le cache, lui, est là dès l'ouverture.
  RouteFetchStatus? _status;
  bool _refreshing = false;

  /// Les voyages dont le pli a été inversé à la main. Un voyage dont un jour tombe
  /// aujourd'hui est déplié d'office, les autres repliés.
  final _toggled = <int>{};

  /// Le tracé que la page de navigation a laissé derrière elle, lu dans son
  /// stockage au rafraîchissement. Rien en cache ici : voir [RouteCatalogFetch].
  NavSessionSummary? _session;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    final result = await widget.fetch.run(
      onArchives: OfflineBackgroundDownloads.instance.noteArchives,
    );
    if (result.status == RouteFetchStatus.ok) {
      await widget.catalog.record(result.routes);
    }
    if (!mounted) return;
    setState(() {
      _status = result.status;
      _session = result.session;
      _refreshing = false;
    });
  }

  void _pick(NavigationTarget target) => Navigator.of(context).pop(target);

  /// Choisir un itinéraire de la liste : en plus de rendre la cible,
  /// **présélectionne le profil dont l'activité correspond** à celle du tracé
  /// (`RouteSummary.activity` ↔ `RidePreset.activity`) — on ouvre une rando, le
  /// profil rando part avec. Silencieux et sans confirmation : c'est le même
  /// geste local que le sélecteur de profil, et la ligne en tête de la feuille
  /// vient de rappeler ce qui allait partir. Un tracé sans activité connue, ou
  /// aucun profil marqué pour elle, laisse le choix courant tel quel.
  Future<void> _pickRoute(RouteSummary route) async {
    final settings = widget.settings;
    if (settings != null) {
      final match = settings.settings.presetForActivity(route.activity);
      if (match != null && match.key != settings.preset.key) {
        await settings.select(match.key);
      }
    }
    if (!mounted) return;
    _pick(NavigationTarget(
      shareToken: route.shareToken,
      label: route.name,
      simulate: widget.simulate,
      simulateFree: widget.simulate && widget.simulateFree,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final routes = widget.catalog.routes;
    final settings = widget.settings;
    final preset = settings?.preset;

    // Un profil sans carte n'a aucun itinéraire à choisir : la feuille se réduit
    // au profil et au départ. Proposer « mes itinéraires » à qui roule sur
    // home-trainer ferait chercher une carte qui ne s'ouvrira pas.
    if (preset != null && !preset.hasMap) {
      return Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => _pick(const NavigationTarget.free()),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Démarrer la sortie'),
            ),
          ],
        ),
      );
    }

    // Toute la page défile d'un bloc : l'en-tête, l'avis puis la liste, qui prend
    // la place qu'il y a. Dans l'ancienne feuille du bas, la liste était
    // plafonnée à 40 % de la hauteur et n'en montrait que quelques lignes.
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_session != null) ...[
                  _resumeTile(_session!),
                  const Divider(),
                ],
                _header(),
                _notice(),
                if (routes.isEmpty) _emptyMessage(),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.paddingOf(context).bottom + 16,
          ),
          sliver: SliverList.builder(
            itemCount: routes.length,
            itemBuilder: (context, i) => _routeEntry(routes[i]),
          ),
        ),
      ],
    );
  }

  /// « Continuer » : le tracé que la page suivait encore il y a peu.
  ///
  /// En tête, et pas au milieu de la liste : rouvrir le sélecteur en pleine
  /// sortie — téléphone rangé, appli revenue à l'accueil — n'a presque jamais
  /// d'autre but que de reprendre là où on en était. Une destination ad hoc
  /// (« naviguer ici ») n'est même joignable que par là : elle n'existe nulle
  /// part côté serveur, donc dans aucune liste.
  Widget _resumeTile(NavSessionSummary session) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.navigation),
      title: const Text('Continuer l\'itinéraire en cours'),
      subtitle: Text(
        session.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _pick(NavigationTarget.resume(label: session.label)),
    );
  }

  Widget _header() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Mes itinéraires',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        if (_refreshing)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Rafraîchir',
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  /// Ce qui s'est passé au dernier rafraîchissement, quand ce n'est pas « tout
  /// va bien ».
  ///
  /// Affiché **même quand la liste n'est pas vide** : une liste qui date sans le
  /// dire est pire qu'une liste absente, parce qu'on lui fait confiance. Et sur
  /// les deux causes possibles, une seule se corrige — autant ne pas les
  /// confondre.
  Widget _notice() {
    final message = switch (_status) {
      RouteFetchStatus.signedOut =>
        'Pas connecté : ouvre l\'écran Compte pour retrouver tes itinéraires.',
      RouteFetchStatus.failed when widget.catalog.updatedAt != null =>
        'Site injoignable — liste du '
            '${formatDateTime(widget.catalog.updatedAt!)}.',
      RouteFetchStatus.failed => 'Site injoignable.',
      _ => null,
    };

    if (message == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        message,
        style: const TextStyle(color: Colors.orange, fontSize: 12),
      ),
    );
  }

  /// Ce qu'on dit quand la liste est vide. Le cas « pas connecté » et le cas
  /// « injoignable » sont déjà portés par [_notice] : ici on ne traite que ce
  /// qu'il reste.
  Widget _emptyMessage() {
    final message = switch (_status) {
      null => 'Chargement…',
      RouteFetchStatus.ok => 'Aucun itinéraire enregistré sur le site.',
      _ => 'Rien en mémoire.',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(message, style: const TextStyle(color: Colors.grey)),
    );
  }

  /// Un voyage ne part pas au premier tap : il se déplie, et l'on choisit un jour —
  /// ou le parcours entier, qui reste proposé en tête.
  Widget _routeEntry(RouteSummary route) {
    if (route.days.isEmpty) return _routeTile(route);
    final today = DateTime.now();
    final open = route.days.any((d) => d.isOn(today)) != _toggled.contains(route.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _routeTile(
          route,
          detail: '${route.days.length} jours ${open ? '▴' : '▾'}',
          onTap: () => setState(() {
            if (!_toggled.remove(route.id)) _toggled.add(route.id);
          }),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: Column(
              children: [
                _routeTile(route, title: 'Tout le parcours'),
                for (final (i, day) in route.days.indexed)
                  _routeTile(
                    day,
                    title: _dayTitle(route, day, i),
                    detail: day.isOn(today)
                        ? 'aujourd\'hui'
                        : day.date == null
                        ? null
                        : '${day.date!.day}.${day.date!.month}.',
                    highlighted: day.isOn(today),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Le site nomme « Voyage · Jour 2 » un jour sans titre : sous le voyage, le
  /// préfixe répété ne ferait que pousser le numéro hors de la ligne.
  static String _dayTitle(RouteSummary trip, RouteSummary day, int index) {
    final prefix = '${trip.name} · ';
    if (day.name.startsWith(prefix)) return day.name.substring(prefix.length);
    return 'Jour ${index + 1} · ${day.name}';
  }

  Widget _routeTile(
    RouteSummary route, {
    String? title,
    String? detail,
    VoidCallback? onTap,
    bool highlighted = false,
  }) {
    return ListenableBuilder(
      listenable: OfflineBackgroundDownloads.instance,
      builder: (context, _) {
        final downloads = OfflineBackgroundDownloads.instance;
        final download = downloads.of(route.shareToken);
        return ListTile(
          contentPadding: highlighted
              ? const EdgeInsets.symmetric(horizontal: 8)
              : EdgeInsets.zero,
          selected: highlighted,
          selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
          selectedColor: Theme.of(context).colorScheme.onPrimaryContainer,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          leading: RoutePreview(
            segments: route.previewSegments,
            fallback: _iconFor(route.activity),
          ),
          title: Text(title ?? route.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            download?.status == BackgroundDownloadStatus.running &&
                    download!.phase.isNotEmpty
                ? '${download.pct} % · ${download.phase}'
                : '${formatDistance(route.distanceM)} · '
                      '${route.elevationGainM.round()} m D+'
                      '${detail == null ? '' : ' · $detail'}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: _offlineButton(route, downloads, download),
          onTap: onTap ?? () => _pickRoute(route),
        );
      },
    );
  }

  /// Télécharger la carte hors ligne **sans quitter la liste** : un WebView
  /// invisible fait le travail (`OfflineBackgroundDownloads`). Le bouton suit son
  /// état — téléchargement (tap = annuler), prêt, échec (tap = réessayer).
  Widget _offlineButton(
    RouteSummary route,
    OfflineBackgroundDownloads downloads,
    BackgroundDownload? download,
  ) {
    final token = route.shareToken;
    switch (download?.status) {
      case BackgroundDownloadStatus.running:
        return IconButton(
          tooltip: 'Voir le téléchargement',
          onPressed: () => downloads.open(context, token),
          icon: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  // Indéterminé tant que la page n'a pas annoncé de progression.
                  value: download!.pct > 0 ? download.pct / 100 : null,
                ),
              ),
              const Icon(Icons.close, size: 14),
            ],
          ),
        );
      case BackgroundDownloadStatus.done:
        // Reste cliquable : c'est par la boîte qu'on élargit la marge, ajoute un fond
        // d'un autre pays ou supprime la carte.
        return IconButton(
          tooltip: 'Carte hors ligne prête — gérer',
          onPressed: downloads.busy ? null : () => downloads.open(context, token),
          icon: const Icon(Icons.download_done, color: Colors.green),
        );
      case BackgroundDownloadStatus.failed:
        return IconButton(
          tooltip: 'Échec du téléchargement — réessayer',
          onPressed: downloads.busy ? null : () => downloads.open(context, token),
          icon: const Icon(Icons.error_outline, color: Colors.orange),
        );
      case null:
        return IconButton(
          tooltip: 'Carte hors ligne (choisir les fonds)',
          // Un seul à la fois : voir `OfflineBackgroundDownloads`.
          onPressed: downloads.busy ? null : () => downloads.open(context, token),
          icon: const Icon(Icons.download_for_offline_outlined),
        );
    }
  }

  static IconData _iconFor(String? activity) => switch (activity) {
    'cycling' => Icons.directions_bike,
    'mtb' => Icons.terrain,
    'hiking' => Icons.hiking,
    // Le site peut gagner une activité sans que l'appli le sache : une
    // ligne sans pictogramme vaut mieux qu'une ligne absente.
    _ => Icons.route,
  };
}
