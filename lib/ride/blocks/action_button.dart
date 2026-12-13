import 'package:flutter/material.dart';

import '../../ui/barred_icon.dart';
import 'block_card.dart';

/// Un bouton d'action générique du tableau de bord : un geste qui agit sur la
/// sortie plutôt qu'une mesure qu'on lit.
///
/// Reprend la mise en forme de [RecordingControl] (`recording_block.dart`) —
/// le bouton plein largeur, la case ronde en compact — sans son état : ici un
/// tap ne fait qu'appeler [onPressed].
class DashboardActionButton extends StatelessWidget {
  const DashboardActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.compact,
    required this.onPressed,
    this.onLongPress,
    this.barred = false,
    this.color,
    this.textColor,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final VoidCallback? onPressed;

  /// Appui long, pour un geste secondaire (ex. repartager le lien d'un partage
  /// de position déjà actif). `null` : aucun.
  final VoidCallback? onLongPress;

  /// [icon] barré en diagonale (voir [BarredIcon]) — le geste qui défait ce
  /// que [icon] propose, sans lui chercher un glyphe sans rapport.
  final bool barred;

  /// Fond réglé dans l'éditeur — voir [DashboardBlock.color]. `null` : le
  /// gris des cartes en compact, le vert-bleu du thème en plein.
  final Color? color;

  /// Texte/icône réglés dans l'éditeur — voir [DashboardBlock.textColor].
  /// N'affecte jamais l'état désactivé (`Colors.white24`), qui reste un état
  /// et non une couleur de composant.
  final Color? textColor;

  /// La largeur à laquelle le bouton large se construit avant mise à
  /// l'échelle. Fixe et non celle de la case : [ScaleToFit] la ramène à la
  /// case réelle.
  static const _fullWidth = 200.0;

  /// Texte/icône par défaut : blanc sur fond sombre, noir sur fond clair, pour
  /// que l'icône reste lisible quelle que soit la couleur choisie.
  static Color contrastOn(Color? background, {Color fallback = Colors.white70}) {
    if (background == null) return fallback;
    return ThemeData.estimateBrightnessForColor(background) == Brightness.light
        ? Colors.black87
        : Colors.white;
  }

  Widget _icon({Color? color}) =>
      barred ? BarredIcon(icon, color: color) : Icon(icon, color: color);

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Tooltip(
        message: label,
        child: Material(
          color: color ?? const Color(0xFF1F2226),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onPressed,
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(12),
            child: Center(
              child: _icon(
                color: onPressed == null ? Colors.white24 : (textColor ?? contrastOn(this.color)),
              ),
            ),
          ),
        ),
      );
    }

    // `BlockSurface` et non `ScaleToFit` seul : sans le fond anthracite des
    // cartes de mesure, ce bouton flottait seul sur le noir de la coquille et
    // détonnait à côté des cartes voisines dans la grille ou la liste.
    return BlockSurface(
      background: color,
      child: SizedBox(
        width: _fullWidth,
        child: FilledButton.icon(
          // Haut : le doigt vise mal sur une route bosselée.
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: color,
            foregroundColor: textColor ?? (color == null ? null : contrastOn(color)),
          ),
          onPressed: onPressed,
          onLongPress: onLongPress,
          icon: _icon(),
          label: Text(label, style: const TextStyle(fontSize: 16)),
        ),
      ),
    );
  }
}
