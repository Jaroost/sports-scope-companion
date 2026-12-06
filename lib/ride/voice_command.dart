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

/// « Change le fond de carte » : la liste des fonds du compte, à choisir à la
/// voix — même effet que le sélecteur de fond du menu.
class ChooseMapStyleVoiceCommand extends VoiceCommand {
  const ChooseMapStyleVoiceCommand();
}

/// « Change de profil » : la liste des profils de sortie, à choisir à la voix.
/// Le profil étant figé au départ de la coquille, le choisir la rouvre.
class ChoosePresetVoiceCommand extends VoiceCommand {
  const ChoosePresetVoiceCommand();
}

/// « Lance un minuteur de 5 minutes » : [duration] est la durée dite, `null`
/// pour « lance le minuteur » sans durée (celle du composant, ou reprise d'un
/// minuteur en pause).
class StartTimerVoiceCommand extends VoiceCommand {
  const StartTimerVoiceCommand([this.duration]);
  final Duration? duration;
}

/// « Arrête le minuteur » : remise à zéro, y compris d'un minuteur fini qui
/// sonne ou clignote encore.
class StopTimerVoiceCommand extends VoiceCommand {
  const StopTimerVoiceCommand();
}

/// « Combien sur le minuteur ? », ou « minuteur » seul.
class TimerStatusVoiceCommand extends VoiceCommand {
  const TimerStatusVoiceCommand();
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

  // Le minuteur d'abord : « arrête le minuteur » porte un verbe d'annulation,
  // « combien il reste sur le minuteur » le « reste » du tracé, « lance un
  // minuteur » l'amorce d'une liste. Le nom seul cède à une page de ce titre.
  if (parseTimerCommand(text) case final timer?) {
    final bareTitle = timer is TimerStatusVoiceCommand &&
        pageTitles.any((title) => normalizeSpoken(title) == text);
    if (!bareTitle) return timer;
  }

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

final _timerNoun = RegExp(r'\b(?:minuteur|minuteurs|minuterie|timer|compte a rebours|countdown)\b');

/// Les phrases qui visent le minuteur, ou `null` si [text] (déjà passé par
/// [normalizeSpoken]) n'en parle pas.
///
/// Une phrase qui commence par un verbe d'affichage (« affiche le minuteur »)
/// n'en est **pas** une : elle vise d'abord une page de ce nom, comme pour
/// [parseVoiceQuestion] — la coquille retombe ici si aucune ne s'appelle
/// ainsi.
VoiceCommand? parseTimerCommand(String text) {
  if (!_timerNoun.hasMatch(text) || _showLead.hasMatch(text)) return null;
  if (RegExp(r'\b(?:annule|annuler|arrete|arreter|arretez|stop|stoppe|stopper|coupe|couper|'
          r'eteins|eteindre|retire|retirer|supprime|supprimer|remets? a zero|reinitialise|'
          r'acquitte|tais toi|silence)\b')
      .hasMatch(text)) {
    return const StopTimerVoiceCommand();
  }
  if (parseSpokenDuration(text) case final duration?) return StartTimerVoiceCommand(duration);
  if (RegExp(r'\b(?:combien|reste|restant|restante|ou en est|temps)\b').hasMatch(text)) {
    return const TimerStatusVoiceCommand();
  }
  if (RegExp(r'\b(?:lance|lancer|lancez|demarre|demarrer|demarrez|commence|commencer|mets|mettre|'
          r'regle|regler|reprends|reprendre|relance|relancer|start|go)\b')
      .hasMatch(text)) {
    return const StartTimerVoiceCommand();
  }
  return const TimerStatusVoiceCommand();
}

const _numberWords = {
  'zero': 0, 'un': 1, 'une': 1, 'deux': 2, 'trois': 3, 'quatre': 4, 'cinq': 5,
  'six': 6, 'sept': 7, 'huit': 8, 'neuf': 9, 'dix': 10, 'onze': 11,
  'douze': 12, 'treize': 13, 'quatorze': 14, 'quinze': 15, 'seize': 16,
  'vingt': 20, 'trente': 30, 'quarante': 40, 'cinquante': 50,
  'soixante': 60, 'cent': 100,
};

const _unitSeconds = {
  'h': 3600, 'heure': 3600, 'heures': 3600,
  'min': 60, 'mins': 60, 'mn': 60, 'minute': 60, 'minutes': 60,
  's': 1, 'sec': 1, 'secs': 1, 'seconde': 1, 'secondes': 1,
};

/// Une durée dite en toutes lettres ou en chiffres, ou `null` s'il n'y en a
/// pas : « 5 minutes », « trente secondes », « 1 minute 30 », « vingt-cinq
/// minutes », « une heure et demie », « 1h30 », « une demi-heure », « un quart
/// d'heure ». [text] doit être déjà passé par [normalizeSpoken] (les traits
/// d'union y sont devenus des espaces).
///
/// Un nombre n'est retenu que suivi d'une unité — « un minuteur » n'est pas
/// une durée — sauf juste après une unité, où il en prend la suivante
/// (« 1 minute 30 » : 30 secondes, « 1 heure 20 » : 20 minutes). Bornée à
/// une seconde au moins, un jour au plus (`TimerBlock.maxDurationS`).
Duration? parseSpokenDuration(String text) {
  final words = text.split(' ');
  var total = 0;
  var found = false;
  // Unité de la dernière quantité lue : fixe celle d'un nombre nu qui suit.
  int? lastUnit;

  /// Le nombre qui commence au mot [i], et le nombre de mots qu'il occupe.
  (int, int)? numberAt(int i) {
    final word = words[i];
    if (RegExp(r'^\d{1,5}$').hasMatch(word)) return (int.parse(word), 1);
    var value = _numberWords[word];
    if (value == null) return null;
    var used = 1;
    // « vingt cinq », « soixante dix », « dix sept », « vingt et un ».
    if (value >= 10 && value % 10 == 0 && value < 100) {
      var j = i + 1;
      if (j < words.length && words[j] == 'et') j++;
      final next = j < words.length ? _numberWords[words[j]] : null;
      if (next != null && next > 0 && next < 20 && (value != 10 || next < 10)) {
        value += next;
        used = j - i + 1;
      }
    }
    return (value, used);
  }

  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    // « 1h30 », « 2h », « 5mn », « 30s ».
    final compact = RegExp(r'^(\d{1,3})(h|mn|min|s)(\d{1,2})?$').firstMatch(word);
    if (compact != null) {
      final unit = _unitSeconds[compact.group(2)]!;
      total += int.parse(compact.group(1)!) * unit;
      if (compact.group(3) case final rest?) total += int.parse(rest) * (unit == 3600 ? 60 : 1);
      lastUnit = unit;
      found = true;
      continue;
    }
    // « demi heure », « quart d heure ».
    if ((word == 'demi' || word == 'quart') && i + 1 < words.length) {
      final j = words[i + 1] == 'd' ? i + 2 : i + 1;
      final unit = j < words.length ? _unitSeconds[words[j]] : null;
      if (unit != null && unit > 1) {
        total += word == 'demi' ? unit ~/ 2 : unit ~/ 4;
        lastUnit = unit;
        found = true;
        i = j;
        continue;
      }
    }
    final number = numberAt(i);
    if (number == null) continue;
    final (value, used) = number;
    final unitIndex = i + used;
    final unit = unitIndex < words.length ? _unitSeconds[words[unitIndex]] : null;
    if (unit != null) {
      total += value * unit;
      lastUnit = unit;
      found = true;
      i = unitIndex;
      // « et demi(e) » : la moitié de cette unité.
      if (i + 2 < words.length && words[i + 1] == 'et' &&
          (words[i + 2] == 'demi' || words[i + 2] == 'demie')) {
        total += unit ~/ 2;
        i += 2;
      }
      continue;
    }
    if (lastUnit != null && lastUnit > 1) {
      // Le nombre nu qui suit une unité : l'unité d'en dessous.
      total += value * (lastUnit == 3600 ? 60 : 1);
      lastUnit = lastUnit == 3600 ? 60 : 1;
      i += used - 1;
    }
  }
  if (!found || total < 1) return null;
  return Duration(seconds: total > 86400 ? 86400 : total);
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
  // « fond de carte », « style de carte » : le mot « carte » seul vise la page.
  if (!shown &&
      choose &&
      RegExp(r'\b(?:fond|fonds|style|styles|calque|tuiles?)\b').hasMatch(text)) {
    return const ChooseMapStyleVoiceCommand();
  }
  // Pas « profil du col » ni d'altitude : ce sont des pages.
  if (!shown &&
      choose &&
      RegExp(r'\bprofils?\b').hasMatch(text) &&
      !RegExp(r'\b(?:col|cols|altitude|elevation|denivele)\b').hasMatch(text)) {
    return const ChoosePresetVoiceCommand();
  }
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
