import 'package:flutter/material.dart';

import '../../dashboard/dashboard_block.dart';
import '../live_share.dart';
import 'action_button.dart';

/// Démarre / arrête le partage de position en direct — voir `LiveShareBlock`.
///
/// Un tap démarre (et ouvre la feuille de partage sur le lien), un tap arrête ;
/// un appui long, partage actif, rouvre la feuille pour renvoyer le lien. Pas
/// d'arrêt au tap seul depuis un autre geste : le fond vert dit l'état, mais un
/// partage de position qu'on coupe sans le vouloir est moins grave qu'un qu'on
/// laisse ouvert — d'où un toggle simple, sans confirmation.
class LiveShareControl extends StatelessWidget {
  const LiveShareControl({
    super.key,
    required this.controller,
    this.mode = LiveShareMode.full,
    this.color,
    this.textColor,
  });

  /// `null` sans carte dans le profil : pas de page pour partager la position.
  final LiveShareController? controller;
  final LiveShareMode mode;
  final Color? color;
  final Color? textColor;

  static const _activeColor = Color(0xFF1B5E20);

  static String _label(LiveShareState state) {
    if (state.busy) return 'Un instant…';
    if (state.error == 'login') return 'Connexion requise';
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
      builder: (context, state, _) => DashboardActionButton(
        icon: state.active ? Icons.location_on : Icons.share_location,
        label: _label(state),
        compact: mode == LiveShareMode.compact,
        onPressed: state.busy ? null : live.toggle,
        onLongPress: state.active ? live.share : null,
        // Le fond réglé dans l'éditeur l'emporte : l'état se lit alors à l'icône.
        color: color ?? (state.active ? _activeColor : null),
        textColor: textColor,
      ),
    );
  }
}
