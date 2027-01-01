import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'live_share_api.dart';

/// Le partage en cours, sur disque : si l'appli meurt sans l'avoir coupé, le
/// lancement suivant sait quoi arrêter.
class LiveShareStore {
  LiveShareStore(this._file);

  final File _file;

  static Future<LiveShareStore> open() async {
    final directory = await getApplicationSupportDirectory();
    return LiveShareStore(File(p.join(directory.path, 'live_share.json')));
  }

  /// Le choix « partager aussi mes capteurs », gardé d'un partage à l'autre.
  /// Sa présence suffit : éteint tant que le fichier n'existe pas.
  File get _sensorsFile => File('${_file.path}.sensors');

  Future<bool> readSensors() => _sensorsFile.exists();

  Future<void> writeSensors(bool on) async {
    try {
      if (on) {
        await _sensorsFile.create(recursive: true);
      } else if (await _sensorsFile.exists()) {
        await _sensorsFile.delete();
      }
    } catch (e) {
      debugPrint('[partage] réglage non écrit : $e');
    }
  }

  Future<LiveShareSession?> read() async {
    try {
      if (!await _file.exists()) return null;
      return LiveShareSession.parse(jsonDecode(await _file.readAsString()));
    } catch (e) {
      debugPrint('[partage] état illisible : $e');
      return null;
    }
  }

  Future<void> write(LiveShareSession? session) async {
    try {
      if (session == null) {
        if (await _file.exists()) await _file.delete();
        return;
      }
      await _file.parent.create(recursive: true);
      final temporary = File('${_file.path}.tmp');
      await temporary.writeAsString(jsonEncode(session.toJson()), flush: true);
      await temporary.rename(_file.path);
    } catch (e) {
      debugPrint('[partage] écriture impossible : $e');
    }
  }
}

/// Coupe le partage quand l'appli est fermée (`LiveShareGuard.kt`) : au balayage
/// depuis les récentes, le code Dart n'a plus le temps de rien faire.
class LiveShareGuard {
  const LiveShareGuard();

  static const _channel = MethodChannel('sports_scope/live_share');

  Future<void> arm(Uri stopUri, String key) =>
      _invoke('arm', {'url': '$stopUri', 'key': key});

  Future<void> disarm() => _invoke('disarm');

  Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } catch (e) {
      // Sans garde, restent l'arrêt au lancement suivant et l'expiration.
      debugPrint('[partage] garde indisponible : $e');
    }
  }
}
