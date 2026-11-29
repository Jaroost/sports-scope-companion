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

/// « Combien il reste ? » : distance et dénivelé restants sur le tracé.
class RemainingVoiceCommand extends VoiceCommand {
  const RemainingVoiceCommand();
}

/// « Mes moyennes » : le bilan de la sortie enregistrée.
class AveragesVoiceCommand extends VoiceCommand {
  const AveragesVoiceCommand();
}

/// « Batteries » : le niveau des capteurs connectés et du téléphone.
class BatteriesVoiceCommand extends VoiceCommand {
  const BatteriesVoiceCommand();
}

/// « Combien de temps pour ce bloc ? », « que faire pendant le bloc ? » : le
/// bloc d'entraînement en cours, son temps restant et sa consigne.
class WorkoutBlockVoiceCommand extends VoiceCommand {
  const WorkoutBlockVoiceCommand();
}

/// « Le prochain col ? »
class NextClimbVoiceCommand extends VoiceCommand {
  const NextClimbVoiceCommand();
}

/// « Ramène-moi au départ / à la maison » : un trajet vers le premier point
/// de la sortie enregistrée.
class ReturnToStartVoiceCommand extends VoiceCommand {
  const ReturnToStartVoiceCommand();
}

/// « Lance un entraînement » : la liste du catalogue, à choisir à la voix.
class ChooseWorkoutVoiceCommand extends VoiceCommand {
  const ChooseWorkoutVoiceCommand();
}

/// « Lance un itinéraire » : la liste « Mes itinéraires », à choisir à la voix.
class ChooseRouteVoiceCommand extends VoiceCommand {
  const ChooseRouteVoiceCommand();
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
  if (parseVoiceQuestion(text) case final question?) return question;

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

final _showLead = RegExp(r'^(?:affiche|afficher|affiches|montre|montrer|ouvre|ouvrir|page)\b');

/// Les questions et les demandes qui ne visent pas une page : ce qu'il reste,
/// les moyennes, les batteries, le bloc, le prochain col, le retour au départ,
/// les listes d'entraînements et d'itinéraires.
///
/// [text] doit être déjà passé par [normalizeSpoken]. Une phrase qui commence
/// par un verbe d'affichage (« affiche les batteries ») n'est **pas** une
/// question : elle vise d'abord une page de ce nom, et la coquille ne retombe
/// sur la question que si aucune page ne s'appelle ainsi — un profil qui a
/// composé sa page Batteries veut la voir, pas l'entendre.
VoiceCommand? parseVoiceQuestion(String text) {
  final shown = _showLead.hasMatch(text);
  // Le bloc avant « il reste » : « combien il reste sur ce bloc » vise
  // l'entraînement, pas le tracé.
  if (RegExp(r'\b(?:bloc|blocs|intervalle|intervalles|fractionne|segment|consigne)\b').hasMatch(text)) {
    return const WorkoutBlockVoiceCommand();
  }
  // Avant la liste des itinéraires : « ramène-moi au départ » n'en choisit pas.
  if (RegExp(r'\b(?:ramene|ramener|ramenes|rentre|rentrer|rentrons|retour|retourne|retourner|'
          r'reviens|revenir|revenons|emmene)\b.*\b(?:depart|maison|chez moi|domicile)\b')
      .hasMatch(text)) {
    return const ReturnToStartVoiceCommand();
  }
  final choose = RegExp(r'\b(?:lance|lancer|lancez|demarre|demarrer|commence|commencer|choisis|'
          r'choisir|charge|charger|nouvel|nouveau|nouvelle|autre|change|changer|liste|mes)\b')
      .hasMatch(text);
  if (choose &&
      RegExp(r'\b(?:entrainements?|seances?|programmes?|workouts?)\b').hasMatch(text)) {
    return const ChooseWorkoutVoiceCommand();
  }
  // Une destination (« lance l'itinéraire vers Annecy ») reste une destination.
  if (choose &&
      RegExp(r'\b(?:itineraires?|parcours|traces?)\b').hasMatch(text) &&
      !RegExp(r'\b(?:vers|jusqu|pour aller)\b').hasMatch(text)) {
    return const ChooseRouteVoiceCommand();
  }
  if (RegExp(r'\b(?:prochain|prochaine|suivant|suivante|next)\b.*\b(?:col|cols|montee|bosse|ascension)\b')
      .hasMatch(text)) {
    return const NextClimbVoiceCommand();
  }
  if (shown) return null;
  if (RegExp(r'\bmoyennes?\b').hasMatch(text)) return const AveragesVoiceCommand();
  if (RegExp(r'\bbatteries?\b').hasMatch(text)) return const BatteriesVoiceCommand();
  if (RegExp(r'\b(?:reste|restent|restant|restante|restants|arrivee)\b').hasMatch(text) ||
      RegExp(r'\bcombien de (?:km|kilometres?)\b').hasMatch(text)) {
    return const RemainingVoiceCommand();
  }
  return null;
}

/// Ce qu'on peut répondre à une liste proposée à la voix.
sealed class ListChoice {
  const ListChoice();
}

/// L'entrée [index] de la liste entière (pas de la page affichée).
class PickListChoice extends ListChoice {
  const PickListChoice(this.index);
  final int index;
}

class NextListPage extends ListChoice {
  const NextListPage();
}

class PreviousListPage extends ListChoice {
  const PreviousListPage();
}

class CancelListChoice extends ListChoice {
  const CancelListChoice();
}

const _ordinals = {
  'premier': 1, 'premiere': 1, 'un': 1, 'une': 1,
  'deuxieme': 2, 'second': 2, 'seconde': 2, 'deux': 2,
  'troisieme': 3, 'trois': 3,
  'quatrieme': 4, 'quatre': 4,
  'cinquieme': 5, 'cinq': 5,
  'sixieme': 6, 'six': 6,
  'septieme': 7, 'sept': 7,
  'huitieme': 8, 'huit': 8,
  'neuvieme': 9, 'neuf': 9,
  'dixieme': 10, 'dix': 10,
  'onze': 11, 'douze': 12, 'treize': 13, 'quatorze': 14, 'quinze': 15,
  'seize': 16, 'vingt': 20,
};

/// La réponse dite devant une liste paginée : [pageStart] est l'index (dans la
/// liste entière) de la première ligne affichée, [pageLength] le nombre de
/// lignes affichées, [labels] la liste entière.
///
/// Deux repères qui ne se confondent pas :
/// - **« premier », « deuxième », « dernier »** comptent dans la page
///   affichée — c'est ce qu'on a sous les yeux et ce qu'on vient d'entendre ;
/// - **un numéro** (« numéro 7 », « ligne 7 », « 7 ») est celui écrit devant
///   la ligne, donc absolu dans la liste.
///
/// Le nom en dernier, sur toute la liste : on peut nommer un itinéraire sans
/// avoir tourné les pages jusqu'à lui.
ListChoice? parseListChoice(
  String heard, {
  required List<String> labels,
  required int pageStart,
  required int pageLength,
}) {
  final text = normalizeSpoken(heard);
  if (text.isEmpty) return null;
  if (RegExp(r'\b(?:annule|annuler|stop|laisse tomber|aucun|aucune|rien|non)\b').hasMatch(text)) {
    return const CancelListChoice();
  }
  if (RegExp(r'\b(?:suivante?s?|d apres|autres?|plus|encore)\b').hasMatch(text)) {
    return const NextListPage();
  }
  if (RegExp(r'\b(?:precedente?s?|d avant|retour|reviens)\b').hasMatch(text)) {
    return const PreviousListPage();
  }

  final words = text
      .split(' ')
      .where((w) => !const {'le', 'la', 'l', 'les', 'du', 'de', 'prends', 'prend', 'choisis',
            'lance', 'celui', 'celle', 'ci', 'ca', 'go', 'itineraire', 'entrainement',
            'programme', 'parcours'}.contains(w))
      .toList();
  if (words.isNotEmpty && words.every((w) => w == 'dernier' || w == 'derniere')) {
    return PickListChoice(pageStart + pageLength - 1);
  }
  // Un numéro : « numéro 7 », « ligne 7 », « 7 », « sept ».
  final number = RegExp(r'^(?:numero |ligne |n |no )?(\d{1,3})$').firstMatch(words.join(' '));
  if (number != null) {
    final n = int.parse(number.group(1)!);
    return n >= 1 && n <= labels.length ? PickListChoice(n - 1) : null;
  }
  final spokenNumber =
      RegExp(r'^(?:numero |ligne )(\w+)$').firstMatch(words.join(' '))?.group(1);
  final spokenN = spokenNumber == null ? null : _ordinals[spokenNumber];
  if (spokenN != null) {
    return spokenN <= labels.length ? PickListChoice(spokenN - 1) : null;
  }
  final single = words.length == 1 ? _ordinals[words.single] : null;
  if (single case final n?) {
    // Un ordinal compte dans la page ; un nombre cardinal nu (« sept ») est le
    // numéro de ligne, comme son écriture en chiffres.
    final ordinal = words.single.endsWith('ieme') ||
        const {'premier', 'premiere', 'second', 'seconde'}.contains(words.single);
    if (ordinal) return n <= pageLength ? PickListChoice(pageStart + n - 1) : null;
    return n <= labels.length ? PickListChoice(n - 1) : null;
  }

  final index = matchPageTitle(text, labels);
  return index == null ? null : PickListChoice(index);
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
    final score = normalized[i]
        .split(' ')
        .where((w) => !stop.contains(w) && words.any((spokenWord) => similarWords(spokenWord, w)))
        .length;
    if (score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  return best;
}

/// Deux mots qu'on tient pour le même : égaux, au pluriel près, ou à une
/// faute près (deux pour un mot long). Un titre tapé dans l'éditeur garde ses
/// fautes (« Battries »), et le moteur de reconnaissance, lui, écrit juste —
/// sans cette tolérance, la page ne se laissait jamais appeler.
bool similarWords(String a, String b) {
  if (a == b) return true;
  String singular(String w) => w.length > 3 && (w.endsWith('s') || w.endsWith('x'))
      ? w.substring(0, w.length - 1)
      : w;
  final x = singular(a), y = singular(b);
  if (x == y) return true;
  final shorter = x.length < y.length ? x.length : y.length;
  if (shorter < 4) return false;
  final allowed = shorter >= 8 ? 2 : 1;
  if ((x.length - y.length).abs() > allowed) return false;
  return _editDistance(x, y) <= allowed;
}

int _editDistance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      current[j] = [previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost]
          .reduce((m, v) => v < m ? v : m);
    }
    previous = current;
  }
  return previous[b.length];
}
