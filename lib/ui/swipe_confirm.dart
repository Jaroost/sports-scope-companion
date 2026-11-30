import 'package:flutter/material.dart';

/// Une boîte de confirmation qui se tranche **d'un glissé** : vers la droite
/// on accepte, vers la gauche on annule — en plus des boutons, jamais à leur
/// place.
///
/// En roulant, viser « Retirer » ou « Y aller » au milieu d'un cahot rate une
/// fois sur deux ; un glissé franc se fait gants aux mains, n'importe où sur
/// l'écran. D'où un détecteur qui couvre **tout l'écran** et pas seulement la
/// boîte : `Dialog` s'aligne au centre d'une zone plein écran, et le détecteur
/// prend cette zone. `translucent` plutôt qu'`opaque` : le tap à côté de la
/// boîte doit continuer d'atteindre la barrière (fermeture habituelle), le tap
/// et le glissé se départagent dans l'arène.
///
/// La boîte **suit le doigt** et se teinte du côté choisi : le geste se lit
/// avant d'être lâché, et un glissé trop court revient au centre sans rien
/// décider — on ne confirme jamais sur un frôlement.
///
/// [onConfirm] `null` : rien à accepter pour l'instant (le popup vocal tant
/// que rien n'a été entendu ni proposé) — le glissé à droite ne fait rien.
/// [onCancel] `null` : idem pour le glissé à gauche.
class SwipeConfirm extends StatefulWidget {
  const SwipeConfirm({
    super.key,
    required this.child,
    this.onConfirm,
    this.onCancel,
  });

  final Widget child;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  /// Distance à parcourir pour trancher. Assez pour ne pas confondre avec un
  /// tap qui glisse sur un cahot, assez peu pour se faire d'un pouce.
  static const threshold = 90.0;

  /// Un lancer franc tranche même plus court que [threshold].
  static const flingVelocity = 700.0;

  /// Les confirmations affichées, la plus récente en dernier.
  static final List<_SwipeConfirmState> _open = [];

  /// Tranche la confirmation affichée **au premier plan** depuis une touche
  /// (télécommande, Di2) : « page suivante » accepte, « page précédente »
  /// annule — le même sens que le glissé, le même sens que les pages.
  ///
  /// Rend `true` dès qu'une confirmation est ouverte, même si le côté demandé
  /// n'a pas d'action pour l'instant (popup vocal encore à l'écoute) : la
  /// touche est alors absorbée plutôt que de tourner la page derrière la boîte,
  /// où le changement passerait inaperçu.
  static bool resolveFromButton({required bool confirm}) {
    if (_open.isEmpty) return false;
    _open.last._resolve(confirm: confirm);
    return true;
  }

  @override
  State<SwipeConfirm> createState() => _SwipeConfirmState();
}

class _SwipeConfirmState extends State<SwipeConfirm> {
  double _dx = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    SwipeConfirm._open.add(this);
  }

  @override
  void dispose() {
    SwipeConfirm._open.remove(this);
    super.dispose();
  }

  /// Une touche tranche comme un glissé abouti. La boîte ne bouge pas : elle se
  /// referme aussitôt, il n'y a rien à suivre des yeux.
  void _resolve({required bool confirm}) {
    if (confirm) {
      widget.onConfirm?.call();
    } else {
      widget.onCancel?.call();
    }
  }

  bool _allowed(double dx) =>
      dx > 0 ? widget.onConfirm != null : dx < 0 && widget.onCancel != null;

  void _update(DragUpdateDetails d) {
    final next = _dx + d.delta.dx;
    setState(() {
      _dragging = true;
      // Du côté sans action, la boîte résiste : elle ne promet pas un geste
      // qui ne fera rien.
      _dx = _allowed(next) ? next : next / 6;
    });
  }

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final dx = _dx;
    setState(() {
      _dragging = false;
      _dx = 0;
    });
    final confirm =
        dx >= SwipeConfirm.threshold ||
        (dx > 0 && v >= SwipeConfirm.flingVelocity);
    final cancel =
        dx <= -SwipeConfirm.threshold ||
        (dx < 0 && v <= -SwipeConfirm.flingVelocity);
    if (confirm) {
      widget.onConfirm?.call();
    } else if (cancel) {
      widget.onCancel?.call();
    }
  }

  /// Les tailles d'une confirmation lue **en roulant** : celles de Material
  /// (titre 24, texte 14, boutons 14) se déchiffrent à l'arrêt, pas à bout de
  /// bras sur un support qui vibre. Posé ici plutôt que dans chaque boîte : une
  /// confirmation enveloppée de [SwipeConfirm] est lisible d'office, et une
  /// nouvelle n'a pas à y penser.
  ///
  /// Par le thème et non par `textScaler` : agrandir *tout* le texte ferait
  /// déborder les molettes du minuteur, dont la hauteur des lignes est fixe.
  /// Ici seuls le titre, le texte et les boutons grossissent ; un texte au
  /// style explicite (le lieu du popup vocal) garde le sien.
  static ThemeData _largeDialogTheme(ThemeData base) {
    final scheme = base.colorScheme;
    const buttonText = TextStyle(fontSize: 20, fontWeight: FontWeight.w600);
    // Plus haut aussi : un bouton de 40 px se rate au guidon.
    const big = ButtonStyle(
      textStyle: WidgetStatePropertyAll(buttonText),
      minimumSize: WidgetStatePropertyAll(Size(88, 56)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
    );
    return base.copyWith(
      dialogTheme: base.dialogTheme.copyWith(
        titleTextStyle: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        contentTextStyle: TextStyle(
          fontSize: 21,
          height: 1.3,
          color: scheme.onSurfaceVariant,
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: big.merge(base.textButtonTheme.style)),
      filledButtonTheme: FilledButtonThemeData(style: big.merge(base.filledButtonTheme.style)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_dx.abs() / SwipeConfirm.threshold).clamp(0.0, 1.0);
    final tint = !_allowed(_dx)
        ? Colors.transparent
        : (_dx > 0 ? Colors.teal : Theme.of(context).colorScheme.error)
              .withValues(alpha: 0.25 * progress);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => setState(() {
        _dragging = false;
        _dx = 0;
      }),
      child: Stack(
        children: [
          // La teinte reste en place derrière la boîte qui glisse, sur tout
          // l'écran : c'est le côté qui compte, pas un pixel sous la boîte.
          Positioned.fill(
            child: IgnorePointer(child: ColoredBox(color: tint)),
          ),
          AnimatedContainer(
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: Theme(data: _largeDialogTheme(Theme.of(context)), child: widget.child),
          ),
        ],
      ),
    );
  }
}
