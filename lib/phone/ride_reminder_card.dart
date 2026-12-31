import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ride_reminder.dart';

/// Le réglage du rappel de départ : quel appareil appairé le déclenche.
class RideReminderCard extends StatefulWidget {
  const RideReminderCard({super.key});

  @override
  State<RideReminderCard> createState() => _RideReminderCardState();
}

class _RideReminderCardState extends State<RideReminderCard> {
  BondedDevice? _device;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final device = await RideReminder.device();
    if (mounted) setState(() => _device = device);
  }

  Future<void> _choose() async {
    // Les deux sont nécessaires : lire les appareils appairés (et recevoir
    // leur connexion), puis afficher la notification.
    final connect = await Permission.bluetoothConnect.request();
    final notify = await Permission.notification.request();
    if (!mounted) return;
    if (!connect.isGranted || !notify.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Il faut autoriser les appareils à proximité et les notifications.',
          ),
        ),
      );
      return;
    }

    final devices = await RideReminder.bondedDevices();
    if (!mounted) return;
    final choice = await showDialog<({BondedDevice? device})>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Appareil du vélo'),
        children: [
          if (devices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(
                'Aucun appareil appairé. Appaire la télécommande dans les '
                'réglages Bluetooth d\'Android.',
              ),
            ),
          for (final device in devices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, (device: device)),
              child: Text(device.name),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, (device: null)),
            child: const Text('Aucun (pas de rappel)'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    await RideReminder.setDevice(choice.device);
    await _load();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.notifications_active_outlined),
      title: const Text('Rappel de départ'),
      subtitle: Text(
        _device == null
            ? 'Proposer d\'enregistrer quand la télécommande se connecte'
            : 'À la connexion de ${_device!.name}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _choose,
    ),
  );
}
