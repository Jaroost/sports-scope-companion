import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../ble/trainer_power_model.dart';

/// Ce que `TrainerPowerModel` répondra, en watts, selon la cadence : une courbe
/// par niveau de résistance relevé, les relevés eux-mêmes en points, et la
/// mesure en direct posée sur la courbe de son niveau.
///
/// Le but est de **voir** les hypothèses avant de rouler dessus : un seul
/// relevé donne une droite supposée (`b = 1`), pas une mesure ; deux relevés
/// à des cadences différentes la plient. Un niveau en cours non relevé est
/// tracé en pointillé : c'est l'interpolation entre ses voisins, ou le niveau
/// le plus proche hors plage, jamais une extrapolation.
class TrainerPowerChart extends StatelessWidget {
  const TrainerPowerChart({
    super.key,
    required this.points,
    required this.currentLevel,
    required this.currentCadence,
  });

  final List<TrainerCalibrationPoint> points;

  /// Niveau actuel du vélo (lu ou saisi), `null` s'il est inconnu.
  final int? currentLevel;

  /// Cadence en direct, `null` si le capteur est muet.
  final double? currentCadence;

  @override
  Widget build(BuildContext context) {
    final model = TrainerPowerModel(points);
    if (model.isEmpty) {
      return Text(
        'La courbe attendue apparaît dès le premier relevé.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final levels = model.calibratedLevels;
    final colors = {
      for (var i = 0; i < levels.length; i++) levels[i]: _levelColor(i, levels.length),
    };
    final live = currentLevel;
    final liveCalibrated = live != null && levels.contains(live);
    final liveColor = live == null
        ? scheme.primary
        : colors[live] ?? scheme.primary;

    final liveWatts = (live != null && currentCadence != null)
        ? model.estimate(resistance: live, cadence: currentCadence!)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 1.5,
          child: CustomPaint(
            painter: _ChartPainter(
              model: model,
              points: points,
              colors: colors,
              liveLevel: live,
              liveCadence: currentCadence,
              liveWatts: liveWatts,
              liveColor: liveColor,
              axisColor: scheme.outline,
              gridColor: scheme.outlineVariant,
              textColor: scheme.onSurfaceVariant,
              pointRing: scheme.surface,
            ),
            size: Size.infinite,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final level in levels)
              _LegendEntry(
                color: colors[level]!,
                label: _lawLabel(model, points, level),
              ),
            if (live != null && !liveCalibrated)
              _LegendEntry(
                color: liveColor,
                dashed: true,
                label: 'Niveau $live (non relevé) · '
                    '${levels.length == 1 || live < levels.first || live > levels.last ? 'niveau le plus proche' : 'interpolé'}',
              ),
          ],
        ),
      ],
    );
  }

  static Color _levelColor(int index, int count) {
    final hue = (210 + index * (300 / math.max(count, 1))) % 360;
    return HSLColor.fromAHSL(1, hue, 0.65, 0.5).toColor();
  }

  static String _lawLabel(
    TrainerPowerModel model,
    List<TrainerCalibrationPoint> points,
    int level,
  ) {
    final b = model.exponentFor(level) ?? 1;
    final count = points.where((p) => p.resistance == level).length;
    final law = 'P ∝ cadence^${b.toStringAsFixed(2)}';
    return count == 1
        ? 'Niveau $level · $law (supposé, 1 relevé)'
        : 'Niveau $level · $law ($count relevés)';
  }
}

class _LegendEntry extends StatelessWidget {
  const _LegendEntry({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 22,
        height: 10,
        child: CustomPaint(painter: _SwatchPainter(color, dashed)),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.color, this.dashed);

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height / 2)
      ..lineTo(size.width, size.height / 2);
    _stroke(
      canvas,
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
      dashed: dashed,
    );
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.color != color || old.dashed != dashed;
}

void _stroke(Canvas canvas, Path path, Paint paint, {required bool dashed}) {
  if (!dashed) {
    canvas.drawPath(path, paint);
    return;
  }
  for (final metric in path.computeMetrics()) {
    var d = 0.0;
    while (d < metric.length) {
      canvas.drawPath(metric.extractPath(d, math.min(d + 5, metric.length)), paint);
      d += 9;
    }
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.model,
    required this.points,
    required this.colors,
    required this.liveLevel,
    required this.liveCadence,
    required this.liveWatts,
    required this.liveColor,
    required this.axisColor,
    required this.gridColor,
    required this.textColor,
    required this.pointRing,
  });

  final TrainerPowerModel model;
  final List<TrainerCalibrationPoint> points;
  final Map<int, Color> colors;
  final int? liveLevel;
  final double? liveCadence;
  final double? liveWatts;
  final Color liveColor;
  final Color axisColor;
  final Color gridColor;
  final Color textColor;
  final Color pointRing;

  static const _left = 40.0;
  static const _bottom = 24.0;
  static const _top = 8.0;
  static const _right = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      _left,
      _top,
      size.width - _right,
      size.height - _bottom,
    );

    // Cadence : 120 tr/min couvre un cycliste ; on s'élargit si un relevé ou
    // la mesure en direct dépasse.
    final maxPointCadence = points.fold<double>(0, (m, p) => math.max(m, p.cadence));
    final cadenceMax = _niceCeil(
      math.max(120, math.max(maxPointCadence, liveCadence ?? 0) * 1.1),
      20,
    );

    // Les courbes tracées : celles des niveaux relevés + celle du niveau en
    // cours s'il n'est pas relevé. L'axe des watts doit toutes les contenir.
    final levels = model.calibratedLevels;
    final drawn = <int>{
      ...levels,
      if (liveLevel != null) liveLevel!,
    };
    var wattsMax = 0.0;
    for (final level in drawn) {
      wattsMax = math.max(
        wattsMax,
        model.estimate(resistance: level, cadence: cadenceMax) ?? 0,
      );
    }
    for (final p in points) {
      wattsMax = math.max(wattsMax, p.watts);
    }
    final wattsTop = _niceCeil(math.max(wattsMax * 1.05, 50), 50);

    Offset at(double cadence, double watts) => Offset(
      plot.left + plot.width * cadence / cadenceMax,
      plot.bottom - plot.height * watts / wattsTop,
    );

    // Quadrillage et graduations.
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final wattsStep = _niceStep(wattsTop / 4);
    for (var w = 0.0; w <= wattsTop + 0.1; w += wattsStep) {
      final y = at(0, w).dy;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _text(canvas, '${w.round()}', Offset(plot.left - 6, y), right: true);
    }
    for (var c = 0.0; c <= cadenceMax + 0.1; c += 20) {
      final x = at(c, 0).dx;
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), grid);
      _text(canvas, '${c.round()}', Offset(x, plot.bottom + 4), centerX: true);
    }
    canvas.drawRect(
      plot,
      Paint()
        ..color = axisColor
        ..style = PaintingStyle.stroke,
    );
    _text(canvas, 'W', Offset(2, plot.top), small: true);
    _text(
      canvas,
      'tr/min',
      Offset(plot.right, size.height - 2),
      right: true,
      baseline: true,
      small: true,
    );

    // Courbes. 60 segments suffisent : une loi de puissance est lisse.
    Path curve(int level) {
      final path = Path();
      const steps = 60;
      for (var i = 0; i <= steps; i++) {
        final c = cadenceMax * i / steps;
        final w = model.estimate(resistance: level, cadence: c) ?? 0;
        final o = at(c, w);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      return path;
    }

    canvas.save();
    canvas.clipRect(plot.inflate(1));
    if (liveLevel != null && !levels.contains(liveLevel)) {
      _stroke(
        canvas,
        curve(liveLevel!),
        Paint()
          ..color = liveColor
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
        dashed: true,
      );
    }
    for (final level in levels) {
      final isLive = level == liveLevel;
      canvas.drawPath(
        curve(level),
        Paint()
          ..color = colors[level]!
          ..strokeWidth = isLive ? 3.5 : 2.2
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.restore();

    // Les relevés : ce qui a été mesuré, par opposition à ce qui est déduit.
    for (final p in points) {
      final o = at(p.cadence, p.watts);
      canvas.drawCircle(o, 5.5, Paint()..color = pointRing);
      canvas.drawCircle(o, 4, Paint()..color = colors[p.resistance] ?? liveColor);
    }

    // La mesure en direct : sur la courbe, c'est ce que le vélo affichera.
    final c = liveCadence;
    final w = liveWatts;
    if (c != null && w != null && c > 0 && c <= cadenceMax) {
      final o = at(c, w);
      final ring = Paint()
        ..color = textColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawLine(
        Offset(o.dx, o.dy),
        Offset(o.dx, plot.bottom),
        ring..color = textColor.withValues(alpha: 0.5),
      );
      canvas.drawCircle(o, 7, Paint()..color = pointRing);
      canvas.drawCircle(
        o,
        7,
        Paint()
          ..color = liveColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      _text(
        canvas,
        '${w.round()} W',
        Offset(o.dx, o.dy - 12),
        centerX: true,
        baseline: true,
        bold: true,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset anchor, {
    bool right = false,
    bool centerX = false,
    bool baseline = false,
    bool small = false,
    bool bold = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: textColor,
          fontSize: small ? 10 : 11,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    var dx = anchor.dx;
    var dy = anchor.dy;
    if (right) dx -= painter.width;
    if (centerX) dx -= painter.width / 2;
    // `baseline` : l'ancre est le bas du texte ; sinon son milieu vertical
    // pour les graduations de l'axe des watts, son haut pour celles du bas.
    if (baseline) {
      dy -= painter.height;
    } else if (right) {
      dy -= painter.height / 2;
    }
    painter.paint(canvas, Offset(dx, dy));
  }

  static double _niceCeil(double value, double step) =>
      (value / step).ceilToDouble() * step;

  static double _niceStep(double raw) {
    for (final step in const [10.0, 20.0, 25.0, 50.0, 100.0, 200.0, 250.0, 500.0]) {
      if (raw <= step) return step;
    }
    return 1000;
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.model != model ||
      old.liveLevel != liveLevel ||
      old.liveCadence != liveCadence ||
      old.liveWatts != liveWatts ||
      old.points != points;
}
