import 'voice_destination.dart';

/// Ce qu'une commande dite peut demander, une fois la phrase comprise.
///
/// Ouverte par la touche ou la case `voice_command` : contrairement à l'entrée
/// « Aller à… (voix) » du menu, l'appli ne pose pas de question précise, elle
/// écoute une phrase libre et en tire l'intention.
sealed class VoiceCommand {
  const VoiceCommand();
}

/// « Navigue vers Annecy » : [query] est le lieu, amorce retirée.
class NavigateVoiceCommand extends VoiceCommand {
  const NavigateVoiceCommand(this.query);
  final String query;
}

/// « Affiche Puissance » : [pageName] est ce qui a été dit, pas encore résolu
/// en page — c'est la coquille qui connaît les titres ([matchPageTitle]).
class ShowPageVoiceCommand extends VoiceCommand {
  const ShowPageVoiceCommand(this.pageName);
  final String pageName;
}

class SleepVoiceCommand extends VoiceCommand {
  const SleepVoiceCommand();
}

class NextPageVoiceCommand extends VoiceCommand {
  const NextPageVoiceCommand();
}

class PreviousPageVoiceCommand extends VoiceCommand {
  const PreviousPageVoiceCommand();
}

class StartLapVoiceCommand extends VoiceCommand {
  const StartLapVoiceCommand();
}

/// « Annule le guidage » : retirer l'itinéraire suivi, la carte restant en
/// navigation libre — même effet que « Retirer l'itinéraire » du menu.
class CancelRouteVoiceCommand extends VoiceCommand {
  const CancelRouteVoiceCommand();
}

/// « Arrête l'entraînement » : détacher le programme, la sortie et
/// l'enregistrement continuant — même effet que la case `toggle_workout`.
class CancelWorkoutVoiceCommand extends VoiceCommand {
  const CancelWorkoutVoiceCommand();
}

/// « Recalcule l'itinéraire » : le détour de la position vers le tracé, celui
/// du bouton « Recalculer » de la page quand on est hors-trace.
class RerouteVoiceCommand extends VoiceCommand {
  const RerouteVoiceCommand();
}

/// Minuscules, sans accents ni ponctuation, espaces resserrés : le moteur hors
/// ligne n'est constant ni sur les accents ni sur les apostrophes, et un titre
/// de page tapé dans l'éditeur non plus.
String normalizeSpoken(String text) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final c = String.fromCharCode(rune);
    final i = from.indexOf(c);
    buffer.write(i >= 0 ? to[i] : c);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r"[^a-z0-9]+"), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}

/// La phrase réduite à une commande, ou `null` si rien ne colle.
///
/// L'ordre des essais compte, du plus spécifique au plus large :
/// - « page suivante » avant « afficher <page> », sans quoi « page » serait
///   pris pour l'amorce d'un nom de page ;
/// - « démarre un tour » avant « afficher <page> » : « affiche les tours »
///   vise la page *Tours*, pas un tour à marquer — c'est le verbe qui tranche ;
/// - « va à la page X » avant la navigation, dont l'amorce « va à » prendrait
///   sinon « la page X » pour un lieu.
///
/// [pageTitles] : une phrase nue égale au titre d'une page (« Puissance »)
/// vaut « afficher cette page » — en roulant, on dit le moins de mots possible.
/// Une phrase nue qui n'est pas un titre n'est **pas** une destination : sans
/// la question « Où allons-nous ? », un mot mal entendu lancerait une recherche
/// de lieu au lieu d'un « je n'ai pas compris ».
VoiceCommand? parseVoiceCommand(String heard, {Iterable<String> pageTitles = const []}) {
  final text = normalizeSpoken(heard);
  if (text.isEmpty) return null;

  // En tête : « arrête la navigation » porte « navigation », amorce d'une
  // destination, et « annule le tour d'entraînement » porte « tour ». C'est le
  // verbe d'annulation qui tranche, mais seulement accompagné de son objet —
  // « annule » seul n'annule rien, on ne devine pas lequel des deux on visait.
  final cancel = RegExp(
    r'\b(?:annule|annuler|annulez|arrete|arreter|arretez|stop|stoppe|stopper|'
    r'retire|retirer|supprime|supprimer|termine|terminer|quitte|quitter|'
    r'desactive|desactiver|coupe|couper|fin)\b',
  ).hasMatch(text);
  if (cancel) {
    if (RegExp(r'\b(?:entrainement|seance|programme|workout|exercice|intervalles?)\b')
        .hasMatch(text)) {
      return const CancelWorkoutVoiceCommand();
    }
    if (RegExp(r'\b(?:guidage|navigation|itineraire|trace|parcours|route|guide)\b')
        .hasMatch(text)) {
      return const CancelRouteVoiceCommand();
    }
  }
  if (RegExp(r'\b(?:recalcule|recalculer|recalculez|recalcul|reroute|rerouter|reroutage)\b')
      .hasMatch(text)) {
    return const RerouteVoiceCommand();
  }

  if (RegExp(r'\b(veille|eteins? (l )?ecran|dors)\b').hasMatch(text)) {
    return const SleepVoiceCommand();
  }
  if (RegExp(r'\b(suivante?|d apres)\b').hasMatch(text)) return const NextPageVoiceCommand();
  if (RegExp(r'\b(precedente?|d avant)\b').hasMatch(text)) return const PreviousPageVoiceCommand();
  if (RegExp(r'^(?:(?:demarre|demarrer|demarrons|lance|lancer|marque|marquer|commence|commencer|nouveau|nouvel|top)\b.*\b(?:tour|lap)\b.*|tour|lap)$')
      .hasMatch(text)) {
    return const StartLapVoiceCommand();
  }

  final show = RegExp(
    r'^(?:affiche|afficher|affiches|montre|montrer|montre moi|ouvre|ouvrir|'
    r'(?:va|vas|aller|allons|passe|passer) (?:a|sur) (?:la )?page|page)\s+'
    r'(?:moi\s+)?(?:la page |l |la |le |les |page )?(.+)$',
  ).firstMatch(text);
  if (show != null) return ShowPageVoiceCommand(show.group(1)!);

  final destination = parseNavigation(heard);
  if (destination != null) return NavigateVoiceCommand(destination);

  for (final title in pageTitles) {
    if (normalizeSpoken(title) == text) return ShowPageVoiceCommand(text);
  }
  return null;
}

/// La page que désigne [spoken] parmi [titles] (index), ou `null`.
///
/// Égalité exacte d'abord, puis inclusion dans un sens ou dans l'autre
/// (« puissance » pour « Puissance & cardio », « page carte » pour « Carte »),
/// puis le plus de mots en commun. Les titres ne sont ni uniques ni garantis
/// non vides : on prend le premier qui gagne, dans l'ordre donné.
int? matchPageTitle(String spoken, List<String> titles) {
  final target = normalizeSpoken(spoken);
  if (target.isEmpty) return null;
  final normalized = [for (final t in titles) normalizeSpoken(t)];

  for (var i = 0; i < normalized.length; i++) {
    if (normalized[i] == target) return i;
  }
  for (var i = 0; i < normalized.length; i++) {
    final t = normalized[i];
    if (t.isEmpty) continue;
    if (RegExp('\\b${RegExp.escape(target)}\\b').hasMatch(t) ||
        RegExp('\\b${RegExp.escape(t)}\\b').hasMatch(target)) {
      return i;
    }
  }
  const stop = {'la', 'le', 'les', 'l', 'de', 'du', 'des', 'd', 'et', 'page', 'a', 'en'};
  final words = target.split(' ').where((w) => !stop.contains(w)).toSet();
  int? best;
  var bestScore = 0;
  for (var i = 0; i < normalized.length; i++) {
    final score = normalized[i].split(' ').where(words.contains).length;
    if (score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  return best;
}
