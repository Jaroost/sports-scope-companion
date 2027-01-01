import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../navigation/navigation_target.dart';
import '../recording/gps_fix.dart';

/// Un partage ouvert sur le site : le lien à donner et de quoi l'alimenter.
@immutable
class LiveShareSession {
  const LiveShareSession({
    required this.token,
    required this.key,
    required this.url,
  });

  final String token;

  /// La clé d'écriture de **ce** partage, et rien d'autre : elle ne permet ni de
  /// lire le compte ni d'en ouvrir un autre. C'est ce qui permet d'envoyer les
  /// positions sans le cookie de session, donc sans page web ouverte.
  final String key;

  final String url;

  Map<String, dynamic> toJson() => {'token': token, 'key': key, 'url': url};

  static LiveShareSession? parse(Object? raw) {
    if (raw is! Map) return null;
    final token = raw['token'];
    final key = raw['key'] ?? raw['write_key'];
    final url = raw['url'];
    if (token is! String || key is! String || url is! String) return null;
    if (token.isEmpty || key.isEmpty || url.isEmpty) return null;
    return LiveShareSession(token: token, key: key, url: url);
  }
}

/// Réponse du site à un envoi. [gone] : le partage n'existe plus (arrêté,
/// expiré, remplacé depuis un autre appareil). [failed] : à retenter.
enum LiveShareReply { ok, gone, failed }

/// Les écritures faites avec la seule clé du partage.
class LiveShareApi {
  const LiveShareApi({this.baseUrl = sportsScopeBaseUrl});

  final String baseUrl;

  Uri positionUri(LiveShareSession session) =>
      Uri.parse('$baseUrl/api/live/${session.token}/position');

  Uri stopUri(LiveShareSession session) =>
      Uri.parse('$baseUrl/api/live/${session.token}');

  /// [fix] nul : simple signe de vie, qui garde le lien valable sans position.
  Future<LiveShareReply> push(LiveShareSession session, GpsFix? fix) => _send(
        'POST',
        positionUri(session),
        session.key,
        fix == null
            ? const {}
            : {
                'lat': fix.lat,
                'lng': fix.lng,
                'speed_mps': fix.speedMps,
                'heading': fix.headingDeg,
                'at': fix.at.millisecondsSinceEpoch / 1000,
              },
      );

  Uri trailUri(LiveShareSession session) =>
      Uri.parse('$baseUrl/api/live/${session.token}/trail');

  /// Le trajet fait avant l'ouverture du partage, en `[lng, lat, epoch]`.
  Future<LiveShareReply> pushTrail(
    LiveShareSession session,
    List<List<num>> points,
  ) =>
      _send('POST', trailUri(session), session.key, {'points': points});

  Uri samplesUri(LiveShareSession session) =>
      Uri.parse('$baseUrl/api/live/${session.token}/samples');

  /// Un lot de mesures (voir `sampleRows`). [reset] : efface d'abord les
  /// précédentes, d'une autre sortie.
  Future<LiveShareReply> pushSamples(
    LiveShareSession session,
    List<List<num?>> rows, {
    bool reset = false,
    String? sport,
  }) =>
      _send('POST', samplesUri(session), session.key,
          {'points': rows, 'sport': sport, if (reset) 'reset': true});

  /// Capteurs coupés : le site efface ce qu'il a reçu.
  Future<LiveShareReply> clearSamples(LiveShareSession session) =>
      _send('DELETE', samplesUri(session), session.key, null);

  Future<LiveShareReply> stop(LiveShareSession session) =>
      _send('DELETE', stopUri(session), session.key, null);

  Future<LiveShareReply> _send(
    String method,
    Uri uri,
    String key,
    Map<String, dynamic>? body,
  ) async {
    HttpClientRequest? pending;
    try {
      return await () async {
        final request = pending = await _client.openUrl(method, uri);
        request.headers
          ..set(HttpHeaders.acceptHeader, 'application/json')
          ..set('X-Live-Key', key);
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.add(utf8.encode(jsonEncode(body)));
        }
        final response = await request.close();
        await response.drain<void>();
        return switch (response.statusCode) {
          >= 200 && < 300 => LiveShareReply.ok,
          404 || 410 => LiveShareReply.gone,
          _ => LiveShareReply.failed,
        };
      }()
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      pending?.abort();
      debugPrint('[partage] envoi impossible : $e');
      return LiveShareReply.failed;
    }
  }

  /// Un seul client, pour réutiliser la connexion d'un envoi à l'autre : la
  /// négociation TLS pèse bien plus lourd qu'une position.
  static final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 90);
}

/// Pourquoi un partage n'a pas pu s'ouvrir.
enum LiveShareError { signedOut, network, outdatedSite, gps }

class LiveShareFailure implements Exception {
  const LiveShareFailure(this.error, [this.message]);

  final LiveShareError error;
  final String? message;

  @override
  String toString() => message ?? error.name;
}

/// Ouvre un partage **avec la session du compte** : un WebView hors écran, pour
/// la même raison que `RouteCatalogFetch` — l'appli n'a pas d'identifiants.
/// Seule étape qui en ait besoin, la suite se fait avec la clé reçue.
Future<LiveShareSession> createLiveShare({
  String baseUrl = sportsScopeBaseUrl,
  Duration timeout = const Duration(seconds: 15),
}) async {
  const channel = 'SportsScopeLiveShare';
  const script = '''
    (async function () {
      var send = function (p) { $channel.postMessage(JSON.stringify(p)); };
      try {
        var headers = { 'Accept': 'application/json' };
        var state = await fetch('/api/live_share', { credentials: 'same-origin', cache: 'no-store', headers: headers });
        if (state.status === 401) return send({ error: 'signedOut' });
        if (!state.ok) return send({ error: 'network' });
        var csrf = (await state.json()).csrf_token;
        if (!csrf) return send({ error: 'outdatedSite' });
        headers['X-CSRF-Token'] = csrf;
        var res = await fetch('/api/live_share', { method: 'POST', credentials: 'same-origin', headers: headers });
        if (res.status === 401) return send({ error: 'signedOut' });
        if (!res.ok) return send({ error: 'network' });
        send({ session: await res.json() });
      } catch (e) {
        send({ error: 'network' });
      }
    })();
  ''';

  final answer = Completer<Object?>();
  try {
    var asked = false;
    final controller = WebViewController();
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.addJavaScriptChannel(
      channel,
      onMessageReceived: (message) {
        if (!answer.isCompleted) answer.complete(jsonDecode(message.message));
      },
    );
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) {
          // Une seule fois : un second POST changerait le jeton, et tuerait le
          // lien qu'on vient de recevoir.
          if (asked) return;
          asked = true;
          unawaited(controller.runJavaScript(script));
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true && !answer.isCompleted) {
            answer.complete(const {'error': 'network'});
          }
        },
      ),
    );
    await controller.loadRequest(Uri.parse('$baseUrl/robots.txt'));

    final result = await answer.future.timeout(timeout);
    if (result is Map) {
      final session = LiveShareSession.parse(result['session']);
      if (session != null) return session;
      for (final error in LiveShareError.values) {
        if (result['error'] == error.name) throw LiveShareFailure(error);
      }
    }
    throw const LiveShareFailure(LiveShareError.outdatedSite);
  } on LiveShareFailure {
    rethrow;
  } catch (e) {
    debugPrint('[partage] ouverture impossible : $e');
    throw const LiveShareFailure(LiveShareError.network);
  }
}
