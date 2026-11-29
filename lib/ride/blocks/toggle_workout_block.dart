import 'package:flutter/material.dart';

import '../../dashboard/dashboard_block.dart';
import '../../recording/ride_recorder.dart';
import '../../ui/swipe_confirm.dart';
import 'action_button.dart';

/// Détache le programme actif de [recorder] après confirmation — seul chemin
/// pour le retirer, partagé par [ToggleWorkoutControl] (tableau de bord,
/// bandeau, encoche) et le menu ⋮ (`RideShellPage._stopWorkout`).
///
/// Même raison que le retrait de l'itinéraire (`RideShellPage._clearRoute`) :
/// c'est sans retour. Rechoisir le même programme le redémarre à son premier
/// bloc ([RideRecorder.startWorkout] compte depuis cet instant), et un bouton
/// posé dans une case de grille se touche par mégarde en roulant. Choisir, en
/// revanche, passe déjà par une feuille : pas de confirmation de ce côté-là.
///
/// Rend `true` si le programme a été retiré.
Future<bool> confirmStopWorkout(BuildContext context, RideRecorder recorder) async {
  final program = recorder.activeWorkout;
  if (program == null) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => SwipeConfirm(
      onConfirm: () => Navigator.of(context).pop(true),
      onCancel: () => Navigator.of(context).pop(false),
      child: AlertDialog(
        title: const Text('Retirer l\'entraînement ?'),
        content: Text(
          '« ${program.name} » s\'arrête ici. La sortie et l\'enregistrement '
          'continuent, les tours déjà faits restent. Le reprendre repartira du '
          'premier bloc.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    ),
  );

  // Le programme a pu changer pendant que la boîte était ouverte (fin
  // naturelle, remplacement depuis un autre écran) : on ne retire que celui
  // qu'on a nommé, jamais son successeur.
  if (confirmed != true || recorder.activeWorkout != program) return false;
  recorder.stopWorkout();
  return true;
}

/// Démarrer un programme d'entraînement, ou détacher celui qui tourne —
/// combinés en un seul bouton, même principe que [RouteControl] pour la
/// navigation : [recorder] dit ce qui est déjà en cours, le bouton pose donc
/// toujours le geste qui reste à faire plutôt que de laisser choisir entre
/// les deux.
///
/// Écoute [recorder] directement plutôt qu'un booléen figé au rendu — même
/// patron que [WorkoutSegmentCard] (`workout_segment_block.dart`) — pour
/// suivre un programme démarré ou arrêté ailleurs (menu ⋮, FAB de l'accueil)
/// sans attendre de reconstruire toute la page.
class ToggleWorkoutControl extends StatelessWidget {
  const ToggleWorkoutControl({
    super.key,
    required this.recorder,
    required this.onChooseWorkout,
    this.mode = ToggleWorkoutMode.full,
    this.color,
    this.textColor,
  });

  final RideRecorder recorder;

  /// Ouvre le choix de programme (`WorkoutPickerSheet`) — voir
  /// `RideShellPage._chooseWorkout`. Toujours utilisable, contrairement à
  /// [RouteControl.onChooseRoute] : un programme se démarre aussi bien sur
  /// home-trainer, sans carte.
  final VoidCallback? onChooseWorkout;

  final ToggleWorkoutMode mode;

  /// Fond/texte réglés dans l'éditeur — voir [DashboardBlock.color]/
  /// [DashboardBlock.textColor].
  final Color? color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final compact = mode == ToggleWorkoutMode.compact;

    return ListenableBuilder(
      listenable: recorder,
      builder: (context, _) => recorder.activeWorkout != null
          ? DashboardActionButton(
              icon: Icons.fitness_center,
              barred: true,
              label: 'Retirer l\'entraînement',
              compact: compact,
              onPressed: () => confirmStopWorkout(context, recorder),
              color: color,
              textColor: textColor,
            )
          : DashboardActionButton(
              icon: Icons.fitness_center,
              label: 'Choisir un entraînement',
              compact: compact,
              onPressed: onChooseWorkout,
              color: color,
              textColor: textColor,
            ),
    );
  }
}
