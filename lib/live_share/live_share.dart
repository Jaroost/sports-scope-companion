import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../recording/gps_fix.dart';
import '../recording/gps_source.dart';
import '../recording/track_point.dart';
import 'live_share_api.dart';
import 'live_share_platform.dart';

@immutable
class LiveShareState {
  const LiveShareState({
    this.url,
    this.busy = false,
    this.error,
    this.message,
    this.sensors = false,
  });

  /// Le lien public à donner — non nul seulement partage actif.
  final String? url;

  /// Ouverture en cours.
  final bool busy;

  /// Le dernier échec d'ouverture, et son détail quand le GPS en donne un.
  final LiveShareError? error;
  final String? message;

  /// Les mesures des capteurs sont aussi partagées (choix de l'utilisateur).
  final bool sensors;

  bool get active => url != null;

  @override
  bool operator ==(Object other) =>
      other is LiveShareState &&
      other.url == url &&
      other.busy == busy &&
      other.error == error &&
      other.message == message &&
      other.sensors == sensors;

  @override
  int get hashCode => Object.hash(url, busy, error, message, sensors);
}

/// Une position au plus toutes les 10 s, et seulement si l'on a bougé ; à
/// l'arrêt, une par minute suffit à dire « toujours là » sans vider la batterie
/// ni le forfait. Même débit que la page web (`useLiveShare.ts`).
bool shouldSendPosition({required Duration? since, required double movedM}) {
  if (since == null) return true;
  if (since < const Duration(seconds: 10)) return false;
  return movedM >= 15 || since >= const Duration(seconds: 60);
}

/// Le trajet déjà enregistré, tel que le site l'attend (`[lng, lat, epoch]`) :
/// un point tous les 40 m comme sa propre traînée, [max] au plus.
List<List<num>> trailHistory(List<TrackPoint> points, {int max = 3000}) {
  final kept = <TrackPoint>[];
  for (final point in points) {
    if (!point.hasPosition) continue;
    if (kept.isNotEmpty &&
        Geolocator.distanceBetween(
                kept.last.lat!, kept.last.lng!, point.lat!, point.lng!) <
            40) {
      continue;
    }
    kept.add(point);
  }
  final stride = (kept.length / max).ceil();
  return [
    for (var i = 0; i < kept.length; i += stride < 1 ? 1 : stride)
      [kept[i].lng!, kept[i].lat!, kept[i].at.millisecondsSinceEpoch ~/ 1000],
  ];
}

/// Les points enregistrés tels que le site les attend :
/// `[epoch, lat, lng, altitude, distance, vitesse, cardio, puissance, cadence]`.
List<List<num?>> sampleRows(List<TrackPoint> points) => [
      for (final p in points)
        [
          p.at.millisecondsSinceEpoch ~/ 1000,
          p.lat,
          p.lng,
          p.baroAltitudeM ?? p.altitudeM,
          p.distanceM.round(),
          p.speedMps ?? p.wheelSpeedMps,
          p.heartRate,
          p.power,
          p.cadence?.round(),
        ],
    ];

/// Les points d'une sortie à partir d'un repère. [id] dit de quelle sortie, pour
/// repartir de zéro quand elle change.
typedef LiveSampleBatch = ({String id, List<TrackPoint> points, int offset});

/// La suite de la sortie en cours, ou à défaut la fin de [lastId] ; `null` s'il
/// n'y a ni l'une ni l'autre. [offset] ne vaut que pour [lastId].
typedef LiveSampleSource = Future<LiveSampleBatch?> Function(
    String? lastId, int offset);

Future<List<TrackPoint>> _noHistory() async => const [];

String? _noSport() => null;

Future<LiveSampleBatch?> _noSamples(String? lastId, int offset) async => null;

/// Le partage de position en direct.
///
/// Il vit au niveau de l'application, pas d'une sortie : le lien reste valable
/// tant qu'on ne l'arrête pas et que l'appli n'est pas fermée, carte ouverte ou
/// non. D'où son propre abonnement au GPS.
class LiveShareController extends ValueNotifier<LiveShareState> {
  LiveShareController({
    required this.gps,
    required this.store,
    this.api = const LiveShareApi(),
    this.create = createLiveShare,
    this.guard = const LiveShareGuard(),
    this.tick = const Duration(seconds: 15),
    this.clock = DateTime.now,
    this.history = _noHistory,
    this.samples = _noSamples,
    this.samplePeriod = const Duration(seconds: 30),
    this.sport = _noSport,
  }) : super(const LiveShareState()) {
    unawaited(_restoreSensors());
  }

  /// Les mesures à envoyer quand les capteurs sont partagés.
  final LiveSampleSource samples;
  final Duration samplePeriod;

  /// Le sport du profil de sortie en cours.
  final String? Function() sport;

  bool _sensors = false;
  String? _sampledId;
  int _sampleOffset = 0;
  DateTime? _sampledAt;
  bool _sampling = false;

  /// Les mesures du site sont à effacer (capteurs coupés, pas encore confirmé).
  bool _clearDue = false;

  final GpsSource gps;
  final Future<LiveShareStore> store;
  final LiveShareApi api;
  final Future<LiveShareSession> Function() create;
  final LiveShareGuard guard;
  final Duration tick;
  final DateTime Function() clock;

  /// Les points de la sortie en cours d'enregistrement, vide sinon : le lien
  /// montre ainsi le trajet depuis le départ, pas depuis son ouverture.
  final Future<List<TrackPoint>> Function() history;

  /// Le trajet déjà fait reste à transmettre (hors réseau : on réessaiera).
  bool _historyDue = false;

  LiveShareSession? _session;

  /// Un partage arrêté dont le site n'a pas encore accusé réception.
  LiveShareSession? _toStop;

  StreamSubscription<GpsFix>? _fixes;
  Timer? _timer;
  Timer? _retry;
  DateTime? _sentAt;
  GpsFix? _sent;
  bool _sending = false;
  bool _disposed = false;

  Future<void> _restoreSensors() async {
    final on = await (await store).readSensors();
    if (_disposed || !on) return;
    _sensors = true;
    _publish();
  }

  void _publish() => value = LiveShareState(
        url: value.url,
        busy: value.busy,
        error: value.error,
        message: value.message,
        sensors: _sensors,
      );

  /// Partager aussi cardio, puissance, cadence… Éteindre les efface du site.
  Future<void> setSensors(bool on) async {
    if (on == _sensors) return;
    _sensors = on;
    _clearDue = !on;
    _resetSamples();
    _publish();
    await (await store).writeSensors(on);
    await (on ? _sendSamples() : _clearSamples());
  }

  void _resetSamples() {
    _sampledId = null;
    _sampleOffset = 0;
    _sampledAt = null;
  }

  Future<void> _clearSamples() async {
    final session = _session;
    // Un envoi encore en vol repeuplerait le site : il effacera à son retour.
    if (session == null || !_clearDue || _sampling) return;
    final reply = await api.clearSamples(session);
    if (reply != LiveShareReply.failed) _clearDue = false;
  }

  /// Par lots, au plus toutes les [samplePeriod] ; un échec renvoie le même lot
  /// au passage suivant.
  Future<void> _sendSamples() async {
    final session = _session;
    if (session == null || !_sensors || _sampling) return;
    final last = _sampledAt;
    if (last != null && clock().difference(last) < samplePeriod) return;
    _sampling = true;
    _sampledAt = clock();
    try {
      while (_sensors && identical(_session, session)) {
        final batch = await samples(_sampledId, _sampleOffset);
        if (batch == null || batch.points.isEmpty) break;
        if (!_sensors || !identical(_session, session)) break;
        final reply = await api.pushSamples(session, sampleRows(batch.points),
            reset: batch.id != _sampledId, sport: sport());
        // « Disparu » : un site pas encore à jour répond 404 ici, c'est l'envoi
        // des positions qui fait foi.
        if (reply != LiveShareReply.ok) break;
        if (!_sensors) break;
        _sampledId = batch.id;
        _sampleOffset = batch.offset;
      }
    } catch (e) {
      debugPrint('[partage] mesures illisibles : $e');
    } finally {
      _sampling = false;
    }
    if (!_sensors) await _clearSamples();
  }

  /// Au lancement : un partage resté sur disque est celui d'une appli fermée,
  /// il n'a plus lieu d'être.
  Future<void> closeOrphan() async {
    final orphan = await (await store).read();
    if (orphan == null || _session != null) return;
    _toStop = orphan;
    await _confirmStop();
  }

  Future<void> start() async {
    if (value.busy || value.active) return;
    value = LiveShareState(busy: true, sensors: _sensors);
    try {
      // La position d'abord : inutile d'ouvrir un lien qui ne montrerait rien.
      await gps.ensureReady();
      final session = await create();
      if (_disposed) return;
      _session = session;
      // Le site n'a qu'un partage par compte : l'ancien vient de mourir.
      _toStop = null;
      _retry?.cancel();
      await (await store).write(session);
      await guard.arm(api.stopUri(session), session.key);
      _sentAt = null;
      _sent = null;
      _fixes = gps.watch().listen(
            _onFix,
            onError: (Object e) => debugPrint('[partage] GPS : $e'),
          );
      _timer = Timer.periodic(tick, (_) => _heartbeat());
      value = LiveShareState(url: session.url, sensors: _sensors);
      _historyDue = true;
      _clearDue = false;
      _resetSamples();
      unawaited(_sendHistory());
      unawaited(_sendSamples());
    } on GpsUnavailable catch (e) {
      value = LiveShareState(
          error: LiveShareError.gps, message: e.message, sensors: _sensors);
    } on LiveShareFailure catch (e) {
      value = LiveShareState(error: e.error, sensors: _sensors);
    } catch (e) {
      debugPrint('[partage] ouverture : $e');
      value = LiveShareState(error: LiveShareError.network, sensors: _sensors);
    }
  }

  /// Coupe l'envoi tout de suite, et retente l'arrêt côté site tant qu'il n'est
  /// pas confirmé.
  Future<void> stop() async {
    final session = _session;
    if (session == null) return;
    _halt();
    _toStop = session;
    await _confirmStop();
  }

  Future<void> _confirmStop() async {
    _retry?.cancel();
    final session = _toStop;
    if (session == null) return;
    final reply = await api.stop(session);
    if (_disposed || !identical(_toStop, session)) return;
    if (reply == LiveShareReply.failed) {
      _retry = Timer(const Duration(seconds: 30), _confirmStop);
      return;
    }
    _toStop = null;
    await (await store).write(null);
    await guard.disarm();
  }

  void _halt() {
    unawaited(_fixes?.cancel());
    _fixes = null;
    _timer?.cancel();
    _session = null;
    value = LiveShareState(sensors: _sensors);
  }

  void _onFix(GpsFix fix) {
    final last = _sent;
    final sentAt = _sentAt;
    final due = shouldSendPosition(
      since: sentAt == null ? null : clock().difference(sentAt),
      movedM: last == null
          ? double.infinity
          : Geolocator.distanceBetween(last.lat, last.lng, fix.lat, fix.lng),
    );
    if (due) unawaited(_push(fix));
  }

  /// Sans fix (tunnel, intérieur), le lien expirerait côté site faute de
  /// nouvelles.
  void _heartbeat() {
    unawaited(_sendHistory());
    unawaited(_sendSamples());
    unawaited(_clearSamples());
    final sentAt = _sentAt;
    if (sentAt != null && clock().difference(sentAt) < const Duration(seconds: 60)) {
      return;
    }
    unawaited(_push(null));
  }

  Future<void> _sendHistory() async {
    final session = _session;
    if (session == null || !_historyDue) return;
    _historyDue = false;
    try {
      final points = trailHistory(await history());
      if (points.isEmpty || !identical(_session, session)) return;
      // « Disparu » n'arrête rien ici : un site pas encore à jour répond 404 à
      // cette route. C'est l'envoi des positions qui fait foi.
      if (await api.pushTrail(session, points) == LiveShareReply.failed) {
        _historyDue = true;
      }
    } catch (e) {
      debugPrint('[partage] trajet déjà fait illisible : $e');
    }
  }

  Future<void> _push(GpsFix? fix) async {
    final session = _session;
    if (session == null || _sending) return;
    _sending = true;
    _sentAt = clock();
    if (fix != null) _sent = fix;
    final reply = await api.push(session, fix);
    _sending = false;
    if (_disposed || !identical(_session, session)) return;
    if (reply == LiveShareReply.gone) {
      _halt();
      await (await store).write(null);
      await guard.disarm();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_fixes?.cancel());
    _timer?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
