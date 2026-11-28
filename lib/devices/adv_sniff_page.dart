import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../navigation/screen_dimmer.dart';

/// Banc d'essai : sniffe les **annonces** BLE (publicité), sans jamais se
/// connecter — la sœur de `GattSniffPage`, qui elle écoute un appareil déjà
/// connecté.
///
/// Pensé pour les télécommandes de lampe et autres gadgets qui ne se
/// connectent à rien : à chaque appui, ils changent le contenu de leur
/// annonce (données constructeur, données de service, parfois la liste des
/// UUID elle-même) et c'est la lampe qui l'écoute. Ce que le téléphone ne
/// peut **pas** voir, c'est une connexion GATT établie entre deux autres
/// appareils : si rien ne bouge ici à l'appui, il faut un vrai sniffer radio.
///
/// Deux temps : la liste de tout ce qui émet autour, triée par dernier
/// changement de contenu (l'appareil qu'on presse remonte en tête), puis le
/// journal d'un appareil — ou de tout ce qui est proche, pour une
/// télécommande qui change d'adresse à chaque appui.
class AdvSniffPage extends StatefulWidget {
  const AdvSniffPage({super.key});

  @override
  State<AdvSniffPage> createState() => _AdvSniffPageState();
}

/// Cible du journal : un appareil précis, ou tous ceux au-dessus du seuil de
/// signal ([_followNear]).
const _followNear = '*';

class _AdvSniffPageState extends State<AdvSniffPage> {
  StreamSubscription<List<ScanResult>>? _scanSub;
  String? _error;

  final _seen = <String, _Sighting>{};

  /// Le seuil de signal : la télécommande est posée à côté du téléphone, les
  /// voisins et leurs montres connectées non. Sans lui, un immeuble noie la
  /// liste sous des dizaines d'émetteurs qui tournent tous leur contenu.
  double _minRssi = -70;

  String? _follow;
  final _entries = <_Entry>[];
  bool _paused = false;

  /// Dernier contenu journalisé, par appareil : on ne journalise que ce qui
  /// **change**, un émetteur répétant la même annonce dix fois par seconde.
  final _lastLogged = <String, _Payload>{};

  final _markerController = TextEditingController();
  final _screen = ScreenDimmer();

  /// Le scan rend une annonce à la fois, des dizaines par seconde : on ne
  /// redessine la liste qu'à cette cadence, sinon l'écran ne suit plus.
  Timer? _repaint;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    // Même raison que `GattSniffPage` : un essai dure plus que le délai de
    // veille, et un écran éteint coupe le scan.
    unawaited(_screen.setKeepScreenOn(true));
    _repaint = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_dirty && mounted) setState(() => _dirty = false);
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    _scanSub = FlutterBluePlus.onScanResults.listen(
      (results) {
        for (final r in results) {
          _onResult(r);
        }
      },
      onError: (Object e) => setState(() => _error = '$e'),
    );
    try {
      // `continuousUpdates` + `oneByOne` : chaque annonce, doublons compris.
      // Sans ça, Android ne rend un appareil qu'une fois par scan et les
      // appuis suivants n'arriveraient jamais. Pas de `timeout` : le scan
      // tient tant que la page est ouverte — le balayage de `DeviceLinker`
      // ne démarre pas pendant ce temps (`isScanningNow`), mais continue de
      // lire nos résultats.
      await FlutterBluePlus.startScan(
        continuousUpdates: true,
        oneByOne: true,
        androidScanMode: AndroidScanMode.lowLatency,
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Scan impossible : $e');
    }
  }

  @override
  void dispose() {
    _repaint?.cancel();
    unawaited(_scanSub?.cancel());
    unawaited(FlutterBluePlus.stopScan());
    unawaited(_screen.setKeepScreenOn(false));
    _markerController.dispose();
    super.dispose();
  }

  void _onResult(ScanResult r) {
    final id = r.device.remoteId.str;
    final payload = _Payload.of(r.advertisementData);
    final now = DateTime.now();
    final s = _seen.putIfAbsent(id, () => _Sighting(id, now));
    final name = r.advertisementData.advName.isNotEmpty
        ? r.advertisementData.advName
        : r.device.platformName;
    if (name.isNotEmpty) s.name = name;
    s.rssi = r.rssi;
    s.lastSeen = now;
    s.connectable = r.advertisementData.connectable;
    if (s.payload != null && s.payload != payload) {
      s.changes++;
      s.lastChange = now;
    }
    s.payload = payload;
    _dirty = true;

    _maybeLog(s, payload);
  }

  void _maybeLog(_Sighting s, _Payload payload) {
    final follow = _follow;
    if (follow == null) return;
    if (follow == _followNear ? s.rssi < _minRssi : follow != s.id) return;
    final previous = _lastLogged[s.id];
    if (previous == payload) return;
    _lastLogged[s.id] = payload;

    final entry = _Entry(
      time: _timeNow(),
      id: s.id,
      rssi: s.rssi,
      payload: payload,
      previous: previous,
    );
    // Dans les logs aussi, pour `adb logcat` sans photographier l'écran.
    debugPrint('[adv] $entry');
    if (_paused) return;
    _entries.insert(0, entry);
    _dirty = true;
  }

  static String _timeNow() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}.'
        '${now.millisecond.toString().padLeft(3, '0')}';
  }

  void _followTarget(String target) {
    setState(() {
      _follow = target;
      _entries.clear();
      _lastLogged.clear();
    });
  }

  void _addMarker() {
    final text = _markerController.text.trim();
    if (text.isEmpty) return;
    final marker = _Entry.marker(time: _timeNow(), note: text);
    debugPrint('[adv] $marker');
    setState(() => _entries.insert(0, marker));
    _markerController.clear();
  }

  Future<void> _export() async {
    if (_entries.isEmpty) return;
    final lines = [for (final e in _entries.reversed) e.toString()];
    final directory = await getTemporaryDirectory();
    final file = File(p.join(directory.path, 'sniff_adv.txt'));
    await file.writeAsString(lines.join('\n'), flush: true);
    if (!mounted) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'text/plain')],
      fileNameOverrides: ['sniff_adv.txt'],
      subject: 'Sniff annonces BLE',
    ));
  }

  @override
  Widget build(BuildContext context) {
    final following = _follow != null;
    return PopScope(
      // Le retour système ramène du journal à la liste, pas hors de la page :
      // on change souvent de cible pendant une séance.
      canPop: !following,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _follow = null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(following ? _followTitle() : 'Sniff annonces (dev)'),
          actions: [
            if (following) ...[
              IconButton(
                onPressed: () => setState(() => _paused = !_paused),
                icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                tooltip: _paused ? 'Reprendre' : 'Mettre en pause',
              ),
              IconButton(
                onPressed: () => setState(_entries.clear),
                icon: const Icon(Icons.clear_all),
                tooltip: 'Vider',
              ),
              IconButton(
                onPressed: _entries.isEmpty ? null : () => unawaited(_export()),
                icon: const Icon(Icons.ios_share),
                tooltip: 'Exporter le journal',
              ),
            ],
          ],
        ),
        body: Column(
          children: [
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(error,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            _rssiSlider(),
            Expanded(child: following ? _log() : _deviceList()),
          ],
        ),
      ),
    );
  }

  String _followTitle() {
    final follow = _follow!;
    if (follow == _followNear) return 'Tout ≥ ${_minRssi.round()} dBm';
    return _seen[follow]?.label ?? follow;
  }

  Widget _rssiSlider() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Text('Signal ≥ ${_minRssi.round()} dBm',
              style: Theme.of(context).textTheme.bodySmall),
          Expanded(
            // Inversé pour se lire comme une portée : à gauche (-30 dBm) seul
            // ce qui est collé au téléphone, à droite (-100 dBm) tout ce qui
            // émet aux alentours.
            child: Slider(
              value: -_minRssi,
              min: 30,
              max: 100,
              divisions: 70,
              onChanged: (v) => setState(() => _minRssi = -v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deviceList() {
    final now = DateTime.now();
    final visible = _seen.values
        .where((s) => s.rssi >= _minRssi)
        .toList()
      // Ce qui vient de changer en tête : c'est l'appareil qu'on presse.
      ..sort((a, b) {
        final byChange = (b.lastChange ?? DateTime(0))
            .compareTo(a.lastChange ?? DateTime(0));
        return byChange != 0 ? byChange : b.rssi.compareTo(a.rssi);
      });

    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Approche la télécommande et appuie : l\'appareil dont l\'annonce '
            'change remonte en tête et s\'allume. Rien ne bouge ? Elle parle '
            'peut-être en connexion directe à la lampe, ou pas en BLE — le '
            'téléphone ne le verra pas.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.wifi_tethering),
          title: const Text('Journal de tout ce qui est proche'),
          subtitle: const Text(
              'Pour une télécommande qui change d\'adresse à chaque appui'),
          onTap: () => _followTarget(_followNear),
        ),
        const Divider(height: 1),
        for (final s in visible)
          ListTile(
            dense: true,
            tileColor: s.lastChange != null &&
                    now.difference(s.lastChange!) < const Duration(seconds: 3)
                ? Theme.of(context).colorScheme.primaryContainer
                : null,
            leading: Text('${s.rssi}',
                style: const TextStyle(fontFamily: 'monospace')),
            title: Text(s.label),
            subtitle: Text(
              '${s.connectable ? 'connectable · ' : ''}'
              '${s.changes} changement(s)\n${s.payload ?? ''}',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            isThreeLine: true,
            onTap: () => _followTarget(s.id),
          ),
      ],
    );
  }

  Widget _log() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _markerController,
                  decoration: const InputDecoration(
                    hintText: 'Repère — ex. « bouton ON »',
                    isDense: true,
                  ),
                  onSubmitted: (_) => _addMarker(),
                ),
              ),
              IconButton(
                onPressed: _addMarker,
                icon: const Icon(Icons.add_circle_outline),
                tooltip: 'Ajouter le repère',
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _entries.isEmpty
              ? const Center(child: Text('En attente d\'un changement…'))
              : ListView.builder(
                  itemCount: _entries.length,
                  itemBuilder: (_, i) => _entryTile(_entries[i]),
                ),
        ),
      ],
    );
  }

  Widget _entryTile(_Entry e) {
    const mono = TextStyle(fontFamily: 'monospace', fontSize: 12);
    if (e.note case final note?) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: Text('${e.time}  ** $note',
            style: mono.copyWith(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.secondary,
            )),
      );
    }
    final changed = TextStyle(
      color: Theme.of(context).colorScheme.primary,
      fontWeight: FontWeight.bold,
    );
    final showId = _follow == _followNear;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Text.rich(TextSpan(style: mono, children: [
        TextSpan(text: '${e.time} ${e.rssi}'),
        if (showId) TextSpan(text: ' ${e.id}'),
        for (final seg in e.payload!.segments) ...[
          TextSpan(text: '\n  ${seg.label} '),
          ..._hexSpans(seg.bytes, e.previous?.segmentFor(seg.label)?.bytes,
              changed),
        ],
      ])),
    );
  }

  /// Comme `GattSniffPage._hexSpans` : l'octet qui diffère de l'annonce
  /// précédente **du même segment** ressort — c'est lui que le bouton code.
  /// Un segment absent de l'annonce précédente n'a rien à comparer.
  List<TextSpan> _hexSpans(List<int> bytes, List<int>? previous, TextStyle changed) {
    return [
      for (var i = 0; i < bytes.length; i++) ...[
        if (i > 0) const TextSpan(text: '-'),
        TextSpan(
          text: _hex(bytes[i]),
          style: previous != null && (i >= previous.length || bytes[i] != previous[i])
              ? changed
              : null,
        ),
      ],
    ];
  }
}

String _hex(int b) => b.toRadixString(16).padLeft(2, '0').toUpperCase();

class _Sighting {
  _Sighting(this.id, this.firstSeen);

  final String id;
  final DateTime firstSeen;
  String name = '';
  int rssi = -127;
  DateTime? lastSeen;
  DateTime? lastChange;
  bool connectable = false;
  int changes = 0;
  _Payload? payload;

  String get label => name.isEmpty ? id : '$name  ($id)';
}

/// Un morceau d'annonce, étiqueté pour que la comparaison se fasse segment par
/// segment : un octet de données constructeur ne se compare pas à un octet de
/// données de service.
class _Segment {
  const _Segment(this.label, this.bytes);

  final String label;
  final List<int> bytes;

  @override
  String toString() => '$label ${bytes.map(_hex).join('-')}';
}

/// Ce que flutter_blue_plus rend d'une annonce — il ne donne pas les octets
/// bruts, seulement leurs champs décodés. Les UUID de service font partie du
/// contenu : certaines télécommandes de lampe premier prix y glissent leur
/// commande, déguisée en liste de services 16 bits.
class _Payload {
  _Payload(this.segments);

  factory _Payload.of(AdvertisementData ad) {
    final segments = <_Segment>[
      for (final MapEntry(:key, :value) in ad.manufacturerData.entries)
        _Segment('M:${key.toRadixString(16).padLeft(4, '0')}', value),
      for (final MapEntry(:key, :value) in ad.serviceData.entries)
        _Segment('S:${key.str}', value),
      for (final (i, uuid) in ad.serviceUuids.indexed)
        _Segment('U$i', uuid.bytes),
      if (ad.txPowerLevel case final tx?) _Segment('TX', [tx & 0xFF]),
    ];
    return _Payload(segments);
  }

  final List<_Segment> segments;

  _Segment? segmentFor(String label) {
    for (final s in segments) {
      if (s.label == label) return s;
    }
    return null;
  }

  late final String _text = segments.join(' | ');

  @override
  bool operator ==(Object other) => other is _Payload && other._text == _text;

  @override
  int get hashCode => _text.hashCode;

  @override
  String toString() => _text.isEmpty ? '(vide)' : _text;
}

/// Une annonce qui a changé, ou un repère tapé à la main — même convention que
/// `_Frame` de `GattSniffPage`.
class _Entry {
  const _Entry({
    required this.time,
    required this.id,
    required this.rssi,
    required this.payload,
    required this.previous,
  }) : note = null;

  const _Entry.marker({required this.time, required this.note})
      : id = '',
        rssi = 0,
        payload = null,
        previous = null;

  final String time;
  final String id;
  final int rssi;
  final _Payload? payload;
  final _Payload? previous;
  final String? note;

  @override
  String toString() =>
      note != null ? '$time  ** $note' : '$time  $id  $rssi  $payload';
}
