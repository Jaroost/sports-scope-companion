import 'dart:async';

import 'package:flutter/foundation.dart';

import '../dashboard/dashboard_block.dart' show BellSound;
import 'blocks/bell_player.dart';

/// Un chronomètre : démarrer/arrêter (même bouton) et remettre à zéro.
///
/// S'appuie sur [Stopwatch] (horloge monotone) : ni changement d'heure ni
/// veille de l'appli ne le font dériver, et il continue de courir pendant
/// qu'aucune carte ne le dessine.
///
/// Notifie aux **changements d'état** seulement (démarré, arrêté, remis à
/// zéro) — jamais à chaque tic. Le défilement des secondes est l'affaire du
/// widget qui l'affiche, qui ne tourne que tant qu'il est à l'écran.
class StopwatchController extends ChangeNotifier {
  final Stopwatch _watch = Stopwatch();

  Duration get elapsed => _watch.elapsed;
  bool get isRunning => _watch.isRunning;

  /// Ni démarré ni cumulé : le bouton « remettre à zéro » n'a rien à faire.
  bool get isZero => !_watch.isRunning && _watch.elapsedMicroseconds == 0;

  void toggle() {
    if (_watch.isRunning) {
      _watch.stop();
    } else {
      _watch.start();
    }
    notifyListeners();
  }

  /// Remet à zéro **et arrête** : on repart d'un chrono vierge, pas d'un
  /// chrono qui continue de tourner sous les doigts.
  void reset() {
    _watch
      ..stop()
      ..reset();
    notifyListeners();
  }
}

/// Un minuteur : compte à rebours depuis [durationS], démarrer/arrêter (même
/// bouton) et remise à zéro.
///
/// **Détecte lui-même son échéance** (un `Timer` d'une seule fois, armé au
/// démarrage) plutôt que de laisser un widget la constater : la page qui le
/// montre peut ne pas être à l'écran quand il se termine, et c'est
/// précisément là que le son compte. Le son est joué par un [BellPlayer] que
/// le minuteur possède (flux d'alarme, traverse le mode silencieux).
///
/// Fini, il le reste jusqu'à un appui : le fond clignote tant qu'on n'a pas
/// acquitté, et l'appui sur le bouton principal remet à zéro.
class TimerController extends ChangeNotifier {
  final Stopwatch _watch = Stopwatch();
  final BellPlayer _bell = BellPlayer(duck: true);
  Timer? _due;
  bool _finished = false;
  int _durationS = 60;
  BellSound? _sound;

  /// La durée réglée sur le téléphone, qui l'emporte sur celle du profil
  /// jusqu'à la fin de la sortie. `null` : celle du profil.
  int? _overrideS;

  /// La durée du profil, dernière reçue de [configure] : celle que reprend
  /// une remise à zéro après une durée ponctuelle ([startFor]).
  int _configuredS = 60;

  /// Réglages du bloc, relus à chaque construction. Un minuteur en cours ou
  /// fini garde sa durée : la changer sous les doigts décalerait l'échéance.
  void configure(int durationS, BellSound? sound) {
    _sound = sound;
    _configuredS = durationS;
    if (!_watch.isRunning && !_finished && _watch.elapsedMicroseconds == 0) {
      _durationS = _overrideS ?? durationS;
    }
  }

  BellSound? get sound => _sound;

  /// La durée réglée, celle d'un départ sans précision.
  Duration get duration => Duration(seconds: _durationS);

  /// Lance un compte à rebours de [duration] **pour cette fois** — la
  /// commande vocale. Contrairement à [setDuration], la remise à zéro rend la
  /// durée du composant : une durée dite une fois ne doit pas devenir celle
  /// du bouton pour le reste de la sortie.
  ///
  /// Un minuteur fini est acquitté d'abord ; un minuteur en cours ou en pause
  /// n'est pas touché (`false`) : on ne décale pas une échéance en cours.
  bool startFor(Duration duration) {
    if (_finished) reset();
    if (!isUntouched || duration.inSeconds < 1) return false;
    _durationS = duration.inSeconds;
    toggle();
    return true;
  }

  /// Règle la durée depuis l'appli, sans passer par le site. Refusé une fois
  /// le minuteur lancé : on ne décale pas une échéance en cours.
  void setDuration(Duration duration) {
    if (!isUntouched || duration.inSeconds < 1) return;
    _overrideS = duration.inSeconds;
    _durationS = _overrideS!;
    notifyListeners();
  }

  bool get isRunning => _watch.isRunning;
  bool get isFinished => _finished;
  bool get isUntouched => !_finished && _watch.elapsedMicroseconds == 0;

  Duration get remaining {
    if (_finished) return Duration.zero;
    final left = Duration(seconds: _durationS) - _watch.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  void toggle() {
    if (_finished) {
      reset();
      return;
    }
    if (_watch.isRunning) {
      _watch.stop();
      _due?.cancel();
    } else {
      _watch.start();
      _due = Timer(remaining, _finish);
    }
    notifyListeners();
  }

  void reset() {
    _due?.cancel();
    _watch
      ..stop()
      ..reset();
    _finished = false;
    _durationS = _overrideS ?? _configuredS;
    unawaited(_bell.stop());
    notifyListeners();
  }

  void _finish() {
    _watch.stop();
    _finished = true;
    // Sans son réglé, la cloche quand même : un minuteur fini sans bruit
    // passe inaperçu dès que sa page n'est pas à l'écran (profil sans carte
    // compris, où rien d'autre ne rappelle qu'il tournait).
    unawaited(_bell.start(_sound ?? BellSound.bell));
    notifyListeners();
  }

  @override
  void dispose() {
    _due?.cancel();
    _bell.dispose();
    super.dispose();
  }
}

/// Les chronomètres de la sortie, par identité (`StopwatchBlock.id`).
///
/// Vit dans la coquille et non dans le widget : le `PageView` reconstruit les
/// pages qu'on quitte, et un chrono qui repartirait de zéro en changeant de
/// page serait inutilisable. Deux composants de même `id` (une page de
/// défilement et une page rangée derrière le menu, par exemple) se partagent
/// donc le même chrono.
class StopwatchRegistry {
  final Map<String, StopwatchController> _byId = {};
  final Map<String, TimerController> _timersById = {};

  StopwatchController of(String id) =>
      _byId.putIfAbsent(id, StopwatchController.new);

  /// Les minuteurs ont leur propre espace d'identités : un chrono et un
  /// minuteur de même `id` ne se confondent pas.
  TimerController timerOf(String id) =>
      _timersById.putIfAbsent(id, TimerController.new);

  /// Le minuteur que lance la voix quand le profil n'a aucun composant
  /// `timer` : affiché par la coquille (`VoiceTimerPill`), jamais par une
  /// page. Hors de [timerOf] : le site accepte n'importe quel identifiant,
  /// aucun ne serait garanti de ne pas tomber sur un composant. Sonne la
  /// cloche — sans page pour clignoter, un minuteur muet finirait sans que
  /// personne le sache.
  final TimerController voiceTimer = TimerController()
    ..configure(300, BellSound.bell);

  void dispose() {
    for (final controller in _byId.values) {
      controller.dispose();
    }
    _byId.clear();
    for (final timer in _timersById.values) {
      timer.dispose();
    }
    _timersById.clear();
    voiceTimer.dispose();
  }
}
