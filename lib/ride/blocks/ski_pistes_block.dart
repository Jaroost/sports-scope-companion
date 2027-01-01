import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../ui/zone_colors.dart';
import '../ski_day.dart';
import 'block_card.dart';

/// D− de la journée par couleur de piste — voir `SkiPistesBlock`.
class SkiPistesCard extends StatelessWidget {
  const SkiPistesCard({super.key, required this.ski, this.color, this.textColor});

  final ValueListenable<SkiDay?>? ski;
  final Color? color;
  final Color? textColor;

  static const _title = 'Pistes';

  /// Mêmes couleurs que le site (`pisteColor`), recopiées à la main ; dans l'ordre affiché.
  static const pistes = {
    'green': ('Verte', Color(0xFF198754)),
    'blue': ('Bleue', Color(0xFF0D6EFD)),
    'red': ('Rouge', Color(0xFFDC3545)),
    'black': ('Noire', Color(0xFF212529)),
    'yellow': ('Jaune', Color(0xFFFFC107)),
    'off': ('Hors piste', Color(0xFF8A94A6)),
  };

  Widget _empty(String line) =>
      BlockCard(title: _title, lines: [line], color: color, textColor: textColor);

  @override
  Widget build(BuildContext context) {
    final source = ski;
    if (source == null) return _empty('Carte requise dans le profil.');
    return ValueListenableBuilder(
      valueListenable: source,
      builder: (context, day, _) {
        final drops = [
          for (final entry in pistes.entries)
            if ((day?.pistes[entry.key] ?? 0) > 0) (entry.value, day!.pistes[entry.key]!),
        ];
        final total = drops.fold<int>(0, (sum, d) => sum + d.$2);
        if (total == 0) return _empty('—');

        final ink = textColor ?? (color == null ? Colors.white : foregroundOf(color!));
        return BlockSurface(
          background: color,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_title, style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 16)),
              const SizedBox(height: 8),
              SizedBox(
                width: 260,
                height: 22,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final ((_, swatch), drop) in drops)
                        Expanded(
                          flex: (drop / total * 1000).round().clamp(1, 1000),
                          child: ColoredBox(color: swatch),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final ((label, swatch), drop) in drops)
                SizedBox(
                  width: 260,
                  child: Row(
                    children: [
                      Container(width: 14, height: 14, color: swatch),
                      const SizedBox(width: 8),
                      Expanded(child: Text(label, style: TextStyle(color: ink, fontSize: 20))),
                      Text(
                        '$drop m · ${(drop / total * 100).round()} %',
                        style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
