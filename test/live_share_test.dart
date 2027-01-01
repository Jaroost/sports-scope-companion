import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/live_share/live_share.dart';
import 'package:sports_scope_companion/live_share/live_share_api.dart';
import 'package:sports_scope_companion/live_share/live_share_platform.dart';
import 'package:sports_scope_companion/recording/gps_fix.dart';
import 'package:sports_scope_companion/recording/gps_source.dart';
import 'package:sports_scope_companion/recording/ride_store.dart';
import 'package:sports_scope_companion/recording/track_point.dart';

class _Gps implements GpsSource {
  final fixes = StreamController<GpsFix>.broadcast();

  @override
  Future<void> ensureReady() async {}

  @override
  Stream<GpsFix> watch() => fixes.stream;
}

class _Api extends LiveShareApi {
  _Api();

  final sent = <String>[];
  LiveShareReply reply = LiveShareReply.ok;

  @override
  Future<LiveShareReply> push(LiveShareSession session, GpsFix? fix) async {
    sent.add(fix == null ? 'ping' : 'fix');
    return reply;
  }

  final trails = <List<List<num>>>[];

  @override
  Future<LiveShareReply> pushTrail(
    LiveShareSession session,
    List<List<num>> points,
  ) async {
    trails.add(points);
    return reply;
  }

  final batches = <({int rows, bool reset})>[];
  int cleared = 0;

  @override
  Future<LiveShareReply> pushSamples(
    LiveShareSession session,
    List<List<num?>> rows, {
    bool reset = false,
    String? sport,
  }) async {
    batches.add((rows: rows.length, reset: reset));
    return reply;
  }

  @override
  Future<LiveShareReply> clearSamples(LiveShareSession session) async {
    cleared++;
    return reply;
  }

  @override
  Future<LiveShareReply> stop(LiveShareSession session) async {
    sent.add('stop ${session.token}');
    return reply;
  }
}

class _Guard extends LiveShareGuard {
  _Guard();

  bool armed = false;

  @override
  Future<void> arm(Uri stopUri, String key) async => armed = true;

  @override
  Future<void> disarm() async => armed = false;
}

const _session =
    LiveShareSession(token: 'abc', key: 'cle', url: 'https://x/live/abc');

void main() {
  late Directory directory;
  late LiveShareStore store;
  late _Gps gps;
  late _Api api;
  late _Guard guard;
  late LiveShareController controller;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('live_share');
    store = LiveShareStore(File('${directory.path}/live_share.json'));
    gps = _Gps();
    api = _Api();
    guard = _Guard();
    controller = LiveShareController(
      gps: gps,
      store: Future.value(store),
      api: api,
      guard: guard,
      create: () async => _session,
    );
  });

  tearDown(() {
    controller.dispose();
    directory.deleteSync(recursive: true);
  });

  GpsFix fix() => GpsFix(at: DateTime.now(), lat: 46.99, lng: 6.93);

  test('démarrer publie le lien, le garde sur disque et arme la garde', () async {
    await controller.start();
    expect(controller.value.url, _session.url);
    expect((await store.read())?.token, 'abc');
    expect(guard.armed, isTrue);

    gps.fixes.add(fix());
    await pumpEventQueue();
    expect(api.sent, ['fix']);
  });

  TrackPoint point(double? lat, int second) => TrackPoint(
        at: DateTime.fromMillisecondsSinceEpoch(second * 1000),
        distanceM: 0,
        lat: lat,
        lng: lat == null ? null : 6.93,
      );

  test('le trajet déjà enregistré part à l\'ouverture', () async {
    final sharing = LiveShareController(
      gps: gps,
      store: Future.value(store),
      api: api,
      guard: guard,
      create: () async => _session,
      history: () async => [point(46.99, 1), point(47.00, 2)],
    );
    addTearDown(sharing.dispose);
    await sharing.start();
    await pumpEventQueue();
    expect(api.trails.single, [
      [6.93, 46.99, 1],
      [6.93, 47.00, 2],
    ]);
  });

  test('le trajet envoyé est allégé : sans position ni points rapprochés', () {
    final history = trailHistory([
      point(null, 0),
      point(46.99, 1),
      point(46.99001, 2),
      point(46.991, 3),
    ]);
    expect(history.map((p) => p.last), [1, 3]);
    expect(
      trailHistory([for (var i = 0; i < 10; i++) point(46 + i * 0.01, i)], max: 4),
      hasLength(lessThanOrEqualTo(4)),
    );
  });

  test('arrêter coupe le lien et efface la trace', () async {
    await controller.start();
    await controller.stop();
    expect(controller.value.active, isFalse);
    expect(api.sent, ['stop abc']);
    expect(await store.read(), isNull);
    expect(guard.armed, isFalse);
  });

  test('un arrêt non confirmé reste à refaire au prochain lancement', () async {
    await controller.start();
    api.reply = LiveShareReply.failed;
    await controller.stop();
    expect(controller.value.active, isFalse);
    expect(await store.read(), isNotNull);
    expect(guard.armed, isTrue);
  });

  test('un partage resté sur disque est coupé au lancement', () async {
    await store.write(_session);
    await controller.closeOrphan();
    expect(api.sent, ['stop abc']);
    expect(await store.read(), isNull);
  });

  test('le site ne connaît plus le partage : on cesse d\'émettre', () async {
    await controller.start();
    api.reply = LiveShareReply.gone;
    gps.fixes.add(fix());
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(controller.value.active, isFalse);
    expect(gps.fixes.hasListener, isFalse);
  });

  test('un échec d\'ouverture ne laisse rien derrière', () async {
    final failing = LiveShareController(
      gps: gps,
      store: Future.value(store),
      api: api,
      guard: guard,
      create: () async =>
          throw const LiveShareFailure(LiveShareError.signedOut),
    );
    await failing.start();
    expect(failing.value.error, LiveShareError.signedOut);
    expect(gps.fixes.hasListener, isFalse);
    failing.dispose();
  });

  test('débit : 10 s au moins, puis un mouvement ou une minute', () {
    bool due(int seconds, double moved) => shouldSendPosition(
        since: Duration(seconds: seconds), movedM: moved);
    expect(shouldSendPosition(since: null, movedM: 0), isTrue);
    expect(due(5, 500), isFalse);
    expect(due(20, 3), isFalse);
    expect(due(20, 20), isTrue);
    expect(due(60, 0), isTrue);
  });

  LiveShareController sensing(List<TrackPoint> recorded) => LiveShareController(
        gps: gps,
        store: Future.value(store),
        api: api,
        guard: guard,
        create: () async => _session,
        samplePeriod: Duration.zero,
        samples: (lastId, offset) async {
          final from = lastId == 'ride' ? offset : 0;
          return (id: 'ride', points: recorded.sublist(from), offset: recorded.length);
        },
      );

  test('les capteurs ne partent que sur demande, et seulement la suite', () async {
    final recorded = [point(46.9, 1), point(46.9, 2)];
    final sharing = sensing(recorded);
    addTearDown(sharing.dispose);

    await sharing.start();
    await pumpEventQueue();
    expect(api.batches, isEmpty);

    await sharing.setSensors(true);
    recorded.add(point(46.9, 3));
    await sharing.setSensors(false);
    expect(api.batches, [(rows: 2, reset: true)]);
    expect(api.cleared, 1);
    expect(await store.readSensors(), isFalse);
  });

  test('un lot refusé est renvoyé tel quel', () async {
    final sharing = sensing([point(46.9, 1)]);
    addTearDown(sharing.dispose);
    await sharing.start();

    api.reply = LiveShareReply.failed;
    await sharing.setSensors(true);
    api.reply = LiveShareReply.ok;
    await sharing.setSensors(false);
    await sharing.setSensors(true);
    expect(api.batches, [(rows: 1, reset: true), (rows: 1, reset: true)]);
  });

  test('la suite d\'une sortie se lit sans la dernière ligne en cours', () async {
    final rides = RideStore(directory);
    final file = rides.pointsFileFor('ride');
    await file.create(recursive: true);
    String line(int second) => jsonEncode(point(46.9, second).toJson());
    await file.writeAsString('${line(1)}\n${line(2)}\n{"t":');

    final first = await rides.pointsAfter('ride', 0, max: 1);
    expect(first.points, hasLength(1));
    final second = await rides.pointsAfter('ride', first.offset);
    expect(second.points.single.at, point(46.9, 2).at.toUtc());
    expect((await rides.pointsAfter('ride', second.offset)).points, isEmpty);
  });
}
