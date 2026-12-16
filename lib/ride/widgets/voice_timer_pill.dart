import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/formats.dart';
import '../stopwatch_registry.dart';

/// Le minuteur lancé à la voix quand le profil n'a aucun composant `timer`
/// (`StopwatchRegistry.voiceTimer`) : aucune page ne le dessine, c'est donc la
/// coquille qui le montre, en pastille en haut à droite, par-dessus toutes les
/// pages.
///
/// Invisible tant qu'il n'a pas été lancé. Vert tant qu'il décompte, gris en
/// pause, rouge clignotant une fois fini — les couleurs de `TimerCard`. Un
/// tap acquitte un minuteur fini ; un appui long l'arrête à tout moment (un
/// tap seul ne coupe pas un compte à rebours : en roulant, on frôle l'écran).
class VoiceTimerPill extends StatefulWidget {
  const VoiceTimerPill({
    super.key,
    required this.controller,
    this.onlyWhenFinished = false,
  });

  /// Pour un minuteur de page : la pastille ne sert qu'à signaler sa fin,
  /// le décompte étant déjà dans la page.
  final bool onlyWhenFinished;

  final TimerController controller;

  @override
  State<VoiceTimerPill> createState() => _VoiceTimerPillState();
}

class _VoiceTimerPillState extends State<VoiceTimerPill> {
  static const _runningColor = Color(0xFF2E7D32);
  static const _flashColor = Color(0xFFC62828);

  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _syncTick();
  }

  @override
  void didUpdateWidget(VoiceTimerPill old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
      _syncTick();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _tick?.cancel();
    super.dispose();
  }

  void _onChanged() {
    _syncTick();
    if (mounted) setState(() {});
  }

  void _syncTick() {
    final c = widget.controller;
    _tick?.cancel();
    _tick = null;
    if (c.isRunning || c.isFinished) {
      _tick = Timer.periodic(
        Duration(milliseconds: c.isFinished ? 500 : 250),
        (_) => mounted ? setState(() {}) : null,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c.isUntouched || (widget.onlyWhenFinished && !c.isFinished)) {
      return const SizedBox.shrink();
    }
    final flashOn =
        c.isFinished && DateTime.now().millisecondsSinceEpoch ~/ 500 % 2 == 0;
    final background = c.isFinished
        ? (flashOn ? _flashColor : Colors.black)
        : (c.isRunning ? _runningColor : Colors.black);

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.only(top: 72, right: 12),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: c.isFinished ? c.reset : null,
            onLongPress: c.reset,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: background.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: c.isFinished ? _flashColor : Colors.white54,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    c.isFinished
                        ? Icons.alarm
                        : (c.isRunning ? Icons.timer_outlined : Icons.pause),
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    c.isFinished ? 'Terminé' : formatDuration(c.remaining),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
