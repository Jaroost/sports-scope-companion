import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// La carte posée dans une case de grille (`MapBlock`) : comment une page
/// opaque laisse voir le WebView qui est peint **derrière elle**.
///
/// Le WebView est unique et reste monté au fond de la pile pour toute la
/// sortie (voir `RideShellPage`) — on ne peut pas le déplacer dans la case. La
/// page se fait donc trouée :
///
///  • [MapHoleFrame] peint le fond de la page partout **sauf** sur le trou ;
///  • [MapHole], la case, ne dessine rien et mesure sa place par rapport au
///    cadre de la page, puis la remonte (`onHole`) à la coquille, qui recadre
///    le WebView exactement dessous et laisse passer les touches du trou vers
///    lui ([MapHoleHitThrough]).
///
/// Le rectangle est relatif au cadre de la page, qui est le même que celui du
/// WebView (même `Positioned` dans la pile de la coquille) : pendant un glissé,
/// la page se translate mais le rectangle mesuré ne bouge pas — le WebView
/// reste en place derrière les pages opaques qui passent, comme la carte
/// plein écran aujourd'hui.

/// Arrondi du trou — celui des cartes de composants (`BlockSurface`), pour que
/// la carte se lise comme une case parmi les autres.
const mapHoleRadius = Radius.circular(12);

class MapHoleScope extends InheritedWidget {
  const MapHoleScope({
    super.key,
    required this.anchor,
    required this.hole,
    required super.child,
  });

  /// Le cadre de la page, par rapport auquel le trou se mesure.
  final GlobalKey anchor;
  final ValueNotifier<Rect?> hole;

  @override
  bool updateShouldNotify(MapHoleScope oldWidget) =>
      anchor != oldWidget.anchor || hole != oldWidget.hole;
}

/// Le fond d'une page qui porte la carte : [color] partout, sauf sur le trou
/// creusé par la [MapHole] qu'elle contient. Tant que le trou n'est pas
/// mesuré, la page est entièrement opaque (premier rendu).
class MapHoleFrame extends StatefulWidget {
  const MapHoleFrame({
    super.key,
    required this.color,
    required this.onHole,
    required this.child,
  });

  final Color color;

  /// Le trou, relatif au cadre de cette page, à chaque fois qu'il change.
  ///
  /// Jamais remis à `null` quand la page est démontée : le `PageView` démonte
  /// les pages éloignées, et le WebView doit garder son cadre derrière les
  /// autres pages plutôt que d'être redimensionné à chaque aller-retour.
  final ValueChanged<Rect> onHole;

  final Widget child;

  @override
  State<MapHoleFrame> createState() => _MapHoleFrameState();
}

class _MapHoleFrameState extends State<MapHoleFrame> {
  final _anchor = GlobalKey();
  final _hole = ValueNotifier<Rect?>(null);

  @override
  void initState() {
    super.initState();
    _hole.addListener(_report);
  }

  void _report() {
    if (_hole.value case final rect?) widget.onHole(rect);
  }

  @override
  void dispose() {
    _hole.removeListener(_report);
    _hole.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MapHoleScope(
      anchor: _anchor,
      hole: _hole,
      child: CustomPaint(
        key: _anchor,
        painter: _HolePainter(color: widget.color, hole: _hole),
        child: widget.child,
      ),
    );
  }
}

class _HolePainter extends CustomPainter {
  _HolePainter({required this.color, required this.hole})
    : super(repaint: hole);

  final Color color;
  final ValueListenable<Rect?> hole;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final full = Offset.zero & size;
    final rect = hole.value;
    if (rect == null) {
      canvas.drawRect(full, paint);
      return;
    }
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(full)
        ..addRRect(RRect.fromRectAndRadius(rect, mapHoleRadius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_HolePainter oldDelegate) =>
      color != oldDelegate.color || hole != oldDelegate.hole;
}

/// La case carte : rien à l'écran, seulement une place mesurée. Hors d'une
/// [MapHoleFrame] (case carte posée là où elle n'a pas de sens), elle reste
/// une case vide.
class MapHole extends SingleChildRenderObjectWidget {
  const MapHole({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MapHoleScope>();
    return RenderMapHole(scope?.anchor, scope?.hole);
  }

  @override
  void updateRenderObject(BuildContext context, RenderMapHole renderObject) {
    final scope = context.dependOnInheritedWidgetOfExactType<MapHoleScope>();
    renderObject
      ..anchor = scope?.anchor
      ..hole = scope?.hole;
  }
}

class RenderMapHole extends RenderProxyBox {
  RenderMapHole(this.anchor, this.hole);

  GlobalKey? anchor;
  ValueNotifier<Rect?>? hole;
  bool _scheduled = false;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {}

  // Transparent aux touches : c'est le WebView, dessous, qui les reçoit.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;

  // La position finale n'est connue qu'une fois toute la page posée : on la
  // lit après le rendu, et le notificateur ne réveille la coquille que si le
  // rectangle a vraiment changé.
  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scheduled || hole == null) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _measure();
    });
  }

  void _measure() {
    final notifier = hole;
    if (!attached) return;
    final frame = anchor?.currentContext?.findRenderObject();
    if (notifier == null || frame is! RenderBox || !frame.attached) return;
    final rect = MatrixUtils.transformRect(
      getTransformTo(frame),
      Offset.zero & size,
    );
    if (notifier.value != rect) notifier.value = rect;
  }
}

/// Laisse passer à travers [child] — le `PageView` des pages de données — les
/// touches qui tombent dans [hole], pour qu'elles atteignent le WebView (et la
/// zone de glissé de la carte) dessous. Un `Scrollable` est opaque aux touches
/// sur toute sa surface : sans ce filtre, le trou se verrait sans se toucher.
class MapHoleHitThrough extends SingleChildRenderObjectWidget {
  const MapHoleHitThrough({super.key, required this.hole, super.child});

  /// Relatif à ce widget ; `null` : rien ne passe.
  final Rect? hole;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMapHoleHitThrough(hole);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMapHoleHitThrough renderObject,
  ) {
    renderObject.hole = hole;
  }
}

class RenderMapHoleHitThrough extends RenderProxyBox {
  RenderMapHoleHitThrough(this.hole);

  Rect? hole;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (hole?.contains(position) ?? false) return false;
    return super.hitTest(result, position: position);
  }
}
