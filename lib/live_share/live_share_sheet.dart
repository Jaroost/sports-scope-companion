import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'live_share.dart';
import 'live_share_api.dart';

/// La feuille de partage d'Android : contacts récents, WhatsApp, SMS…
Future<void> sendLiveShareLink(String url) async {
  await SharePlus.instance.share(ShareParams(
    text: 'Suis ma position en direct : $url',
    subject: 'Position en direct',
  ));
}

String liveShareErrorText(LiveShareState state) => switch (state.error) {
      LiveShareError.signedOut =>
        'Connecte-toi à ton compte (Réglages) pour partager ta position.',
      LiveShareError.gps => state.message ?? 'Position indisponible.',
      LiveShareError.outdatedSite =>
        'Le site ne sait pas encore partager avec cette version de l\'appli.',
      LiveShareError.network => 'Impossible de joindre le site. Réessaie.',
      null => '',
    };

/// Démarre le partage puis ouvre directement l'envoi du lien.
Future<void> startAndSendLiveShare(LiveShareController controller) async {
  await controller.start();
  final url = controller.value.url;
  if (url != null) await sendLiveShareLink(url);
}

/// Le menu « Partager ma position », depuis l'accueil comme en sortie.
Future<void> showLiveShareSheet(
  BuildContext context,
  LiveShareController controller,
) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ValueListenableBuilder<LiveShareState>(
            valueListenable: controller,
            builder: (context, state, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  state.active ? 'Position partagée' : 'Partager ma position',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Toute personne ayant le lien voit où tu es, le trajet '
                  'parcouru et l\'itinéraire suivi, sans compte. '
                  'Le lien reste valable tant que tu n\'arrêtes pas le partage '
                  'et que l\'appli n\'est pas fermée.',
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: state.sensors,
                  onChanged: controller.setSensors,
                  title: const Text('Partager aussi mes capteurs'),
                  subtitle: const Text(
                    'Cardio, puissance, cadence, vitesse et altitude, avec '
                    'graphiques et stats, pendant un enregistrement. Visibles '
                    'par toute personne ayant le lien, effacés à l\'arrêt.',
                  ),
                ),
                if (state.error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    liveShareErrorText(state),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                if (state.url case final url?) ...[
                  FilledButton.icon(
                    onPressed: () => sendLiveShareLink(url),
                    icon: const Icon(Icons.send),
                    label: const Text('Envoyer le lien'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: controller.stop,
                    icon: const Icon(Icons.location_off),
                    label: const Text('Arrêter le partage'),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: state.busy
                        ? null
                        : () => startAndSendLiveShare(controller),
                    icon: const Icon(Icons.share_location),
                    label: Text(state.busy ? 'Un instant…' : 'Partager et envoyer le lien'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
