import 'package:flutter/services.dart';

/// Un appareil Bluetooth appairé au téléphone.
typedef BondedDevice = ({String address, String name});

/// La notification « Démarrer l'enregistrement ? » à la connexion d'un appareil
/// choisi — voir `RideReminder.kt`. Sans canal (tests, hors Android), tout est
/// sans effet.
class RideReminder {
  RideReminder._();

  static const _channel = MethodChannel('sports_scope/ride_reminder');

  /// [onStart] est appelé quand la notification est touchée, appli déjà lancée
  /// comme à froid.
  static Future<void> listen(Future<void> Function() onStart) async {
    Future<void> consume() async {
      if (await _invoke<bool>('takeStart') == true) await onStart();
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'startRequested') await consume();
    });
    await consume();
  }

  static Future<void> setRecording(bool recording) =>
      _invoke<void>('setRecording', recording);

  static Future<BondedDevice?> device() async {
    final raw = await _invoke<Map<Object?, Object?>>('device');
    return raw == null ? null : _parse(raw);
  }

  /// `null` coupe le rappel.
  static Future<void> setDevice(BondedDevice? device) => _invoke<void>(
    'setDevice',
    {'address': device?.address, 'name': device?.name},
  );

  static Future<List<BondedDevice>> bondedDevices() async {
    final raw = await _invoke<List<Object?>>('bondedDevices');
    return [
      for (final entry in raw ?? const [])
        _parse(entry! as Map<Object?, Object?>),
    ];
  }

  static BondedDevice _parse(Map<Object?, Object?> raw) =>
      (address: raw['address']! as String, name: raw['name']! as String);

  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
