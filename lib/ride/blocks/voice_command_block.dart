import 'package:flutter/material.dart';

import 'action_button.dart';

/// Ouvre le micro pour une commande dite, en case de bandeau ou d'encoche —
/// même geste que la touche `voice_command` (`VoiceCommandAction`). Grisée
/// quand la coquille ne fournit pas de [onPressed].
class VoiceCommandControl extends StatelessWidget {
  const VoiceCommandControl({super.key, required this.onPressed, this.color});

  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => DashboardActionButton(
        icon: Icons.mic,
        label: 'Voix',
        compact: true,
        onPressed: onPressed,
        color: color,
      );
}
