import 'package:flutter/material.dart';

import '../../dashboard/dashboard_block.dart';
import '../../live_share/live_share.dart';
import '../../live_share/live_share_api.dart';
import '../../live_share/live_share_sheet.dart';
import 'action_button.dart';

/// Démarre / arrête le partage de position en direct — voir `LiveShareBlock`.
///
/// Un tap démarre (et ouvre l'envoi du lien), un tap arrête ; un appui long,
/// partage actif, renvoie le lien. Toggle simple, sans confirmation : couper un
/// partage sans le vouloir est moins grave que d'en laisser un ouvert.
class LiveShareControl extends StatelessWidget {
  const LiveShareControl({
    super.key,
    required this.controller,
    this.mode = LiveShareMode.full,
    this.color,
    this.textColor,
  });

  /// `null` hors de l'application (aperçus, tests).
  final LiveShareController? controller;
  final LiveShareMode mode;
  final Color? color;
  final Color? textColor;

  static const _activeColor = Color(0xFF1B5E20);

  static String _label(LiveShareState state) {
    if (state.busy) return 'Un instant…';
    if (state.error == LiveShareError.signedOut) return 'Connexion requise';
    if (state.error != null) return 'Échec — réessayer';
    return state.active ? 'Arrêter le partage' : 'Partager ma position';
  }

  @override
  Widget build(BuildContext context) {
    final live = controller;
    if (live == null) {
      return DashboardActionButton(
        icon: Icons.share_location,
        label: 'Partager ma position',
        compact: mode == LiveShareMode.compact,
        onPressed: null,
        color: color,
        textColor: textColor,
      );
    }
    return ValueListenableBuilder<LiveShareState>(
      valueListenable: live,
      builder: (context, state, _) {
        final url = state.url;
        return DashboardActionButton(
          icon: state.active ? Icons.location_on : Icons.share_location,
          label: _label(state),
          compact: mode == LiveShareMode.compact,
          onPressed: state.busy
              ? null
              : () => state.active ? live.stop() : startAndSendLiveShare(live),
          onLongPress: url == null ? null : () => sendLiveShareLink(url),
          // Le fond réglé dans l'éditeur l'emporte : l'état se lit alors à l'icône.
          color: color ?? (state.active ? _activeColor : null),
          textColor: textColor,
        );
      },
    );
  }
}
