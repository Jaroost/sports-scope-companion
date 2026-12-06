import 'package:flutter/material.dart';

/// Ouvre [builder] dans une **dialogue plein écran** (barre de titre, croix de
/// fermeture) et rend ce que le contenu passe à `Navigator.pop`.
///
/// Remplace les feuilles qui montaient du bas : une liste d'itinéraires ou de
/// profils y était à l'étroit, et une page entière se lit mieux au départ, sous
/// les gants comme au soleil. Le contenu garde son contrat — il rend sa valeur
/// par `Navigator.of(context).pop(valeur)`, exactement comme dans une feuille.
Future<T?> showFullScreenDialog<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  return Navigator.of(context).push<T>(
    MaterialPageRoute<T>(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(top: false, child: builder(context)),
      ),
    ),
  );
}
