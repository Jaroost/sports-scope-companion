import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// L'état du partage de position en direct, tel que la page de navigation le
/// publie (message `live_share`).
@immutable
class LiveShareState {
  const LiveShareState({
    this.active = false,
    this.url,
    this.error,
    this.busy = false,
  });

  final bool active;

  /// Le lien public à donner — non nul seulement partage actif.
  final String? url;

  /// `login` : le compte n'est pas connecté dans le WebView, rien ne peut être
  /// partagé. `network`/`unknown` : échec du démarrage. `timeout` : la page n'a
  /// pas répondu (pas de carte chargée).
  final String? error;

  /// Un ordre est parti, la réponse de la page n'est pas encore là.
  final bool busy;

  @override
  bool operator ==(Object other) =>
      other is LiveShareState &&
      other.active == active &&
      other.url == url &&
      other.error == error &&
      other.busy == busy;

  @override
  int get hashCode => Object.hash(active, url, error, busy);
}

/// Pilote le partage de position en direct.
///
/// Le téléphone n'a **aucun identifiant** : c'est la page de navigation (le
/// WebView, qui porte la session et reçoit le GPS) qui parle à Rails. Ici on ne
/// fait que lui donner l'ordre de démarrer ou d'arrêter, lire sa réponse, et
/// ouvrir la feuille de partage du système sur le lien reçu.
class LiveShareController extends ValueNotifier<LiveShareState> {
  LiveShareController({
    required this.command,
    this.replyTimeout = const Duration(seconds: 20),
  }) : super(const LiveShareState());

  /// Donne l'ordre à la page (`setLiveShare`). `true` démarre, `false` arrête.
  final Future<void> Function(bool on) command;

  final Duration replyTimeout;

  /// Ouvrir la feuille de partage dès que le lien arrive : un tap sur « Partager
  /// ma position » doit finir par un lien à envoyer, sans second geste.
  bool _shareOnArrival = false;
  Timer? _timeout;

  /// Range un message `live_share`. Illisible : ignoré.
  void accept(Map<dynamic, dynamic> json) {
    if (json['type'] != 'live_share') return;
    _timeout?.cancel();
    final active = json['active'] == true;
    final url = json['url'];
    final error = json['error'];
    value = LiveShareState(
      active: active,
      url: active && url is String && url.isNotEmpty ? url : null,
      error: error is String ? error : null,
    );
    if (_shareOnArrival && value.active && value.url != null) {
      _shareOnArrival = false;
      unawaited(share());
    } else if (!active) {
      _shareOnArrival = false;
    }
  }

  /// Démarre s'il est arrêté (puis ouvre la feuille de partage), arrête sinon.
  Future<void> toggle() async {
    if (value.busy) return;
    final starting = !value.active;
    _shareOnArrival = starting;
    value = LiveShareState(active: value.active, url: value.url, busy: true);
    // Une page non chargée ne répondra jamais : on ne reste pas « en cours ».
    _timeout?.cancel();
    _timeout = Timer(replyTimeout, () {
      _shareOnArrival = false;
      value = LiveShareState(active: value.active, url: value.url, error: 'timeout');
    });
    await command(starting);
  }

  /// Rouvre la feuille de partage sur le lien en cours.
  Future<void> share() async {
    final url = value.url;
    if (url == null) return;
    await SharePlus.instance.share(ShareParams(
      text: 'Suis ma position en direct : $url',
      subject: 'Position en direct',
    ));
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }
}
