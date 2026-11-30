import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Ce que dit le cycliste, réduit au lieu : « itinéraire vers Annecy » → « Annecy ».
///
/// L'appli pose elle-même la question (« Où allons-nous ? »), donc une réponse
/// nue (« Annecy ») est valable : on retire l'amorce *si elle y est* plutôt que
/// d'exiger une formule. `null` seulement quand il ne reste rien.
String? parseDestination(String heard) {
  var text = heard.trim();
  if (text.isEmpty) return null;
  text = text.replaceFirst(_destinationLead, '').trim();
  // L'article qui suit parfois l'amorce (« vers le col de la Forclaz ») fait
  // partie du nom : on le garde, Nominatim s'en accommode.
  return text.isEmpty ? null : text;
}

/// Comme [parseDestination], mais l'amorce est **exigée** : `null` si la phrase
/// ne commence pas par « navigue vers », « itinéraire pour », « va à »… C'est
/// la lecture d'une commande libre (`parseVoiceCommand`), où rien n'a demandé
/// un lieu : un mot seul n'y est pas une destination.
String? parseNavigation(String heard) {
  final text = heard.trim();
  final match = _destinationLead.firstMatch(text);
  if (match == null || match.end == 0) return null;
  final rest = text.substring(match.end).trim();
  return rest.isEmpty ? null : rest;
}

/// Amorces courantes, de la plus longue à la plus courte — l'alternation d'une
/// regex prend la première qui colle, pas la plus longue.
final _destinationLead = RegExp(
  r"^(?:(?:calcule|trace|donne[- ]moi|fais[- ]moi|lance)\s+(?:un\s+|l['’]\s*)?)?"
  r"(?:itin[ée]raire|navigation|route|chemin)\s+(?:pour\s+(?:aller\s+)?|vers|jusqu['’]\s*[àa]|[àa])\s+"
  r"|^(?:naviguer|naviguons|navigue|emm[èe]ne[- ]moi|conduis[- ]moi|guide[- ]moi|direction|"
  // « Cherche / trouve-moi la boulangerie la plus proche » : on demande un lieu pour
  // y aller, la confirmation dite ensuite rattrape un malentendu.
  r"(?:je\s+)?cherche[- ]moi|(?:je\s+)?cherche|chercher|trouve[- ]moi|trouve|trouver|"
  r"je\s+veux\s+aller|va|vas|aller|allons|on va)"
  r"\s+(?:vers|jusqu['’]\s*[àa]|[àa]|en|au|aux|dans)?\s*",
  caseSensitive: false,
);

/// « oui » ou « non » dans une réponse libre ; `null` si ni l'un ni l'autre
/// (bruit, mot sans rapport) — l'appelant traite alors le silence comme un non.
/// Le refus l'emporte : « non, annule » ne doit jamais lancer un trajet.
bool? parseYesNo(String heard) {
  final text = heard.toLowerCase();
  if (RegExp(r"\b(non|annule|annuler|stop|arr[êe]te|laisse tomber)\b").hasMatch(text)) {
    return false;
  }
  if (RegExp(r"\b(oui|ouais|ok|okay|d['’]accord|vas-y|allez|go|confirme|c['’]est bon|exact)\b")
      .hasMatch(text)) {
    return true;
  }
  return null;
}

/// Écoute et voix de la destination dictée. Un objet par page de sortie ;
/// [dispose] coupe micro et synthèse.
///
/// Jamais d'exception vers l'appelant : micro refusé, service de reconnaissance
/// absent, pas de moteur de voix — chacun vaut « rien entendu » / « pas de voix »
/// et la sortie continue.
class VoiceDestination {
  final _stt = SpeechToText();
  final _tts = FlutterTts();
  bool _sttReady = false;
  bool _ttsReady = false;

  /// L'écoute en cours et ce qu'elle a entendu jusque-là. Des champs et non des
  /// variables locales : `onError` / `onStatus` sont posés une fois pour toutes
  /// à l'initialisation, ils doivent atteindre l'écoute du moment.
  Completer<String?>? _pending;
  String _heard = '';

  /// Numéro de l'écoute en cours, et vrai une fois que *son* micro est ouvert
  /// (statut `listening`). Le moteur hors ligne livre le résultat final d'une
  /// écoute plusieurs secondes après son `done` : ces événements en retard
  /// tombaient sur l'écoute suivante (la confirmation « oui ») et la coupaient
  /// aussitôt. Tout événement d'une autre session, ou arrivé avant l'ouverture
  /// du micro, est ignoré.
  int _session = 0;
  bool _live = false;

  /// Ce que le moteur a compris jusque-là, mot après mot (résultats partiels
  /// compris) : le popup d'écoute l'affiche en direct. Vidé à chaque ouverture
  /// du micro.
  final heard = ValueNotifier<String>('');

  /// Vrai pendant une écoute : le popup n'accepte le glissé « valider »
  /// ([commit]) que tant que le micro est ouvert.
  final listening = ValueNotifier<bool>(false);

  /// Vrai pendant que l'appli parle : le popup permet alors de passer la
  /// phrase ([skipSpeech]) plutôt que d'attendre qu'elle se termine.
  final speaking = ValueNotifier<bool>(false);

  /// Coupe la phrase en cours : [speak] rend aussitôt la main (le plugin
  /// résout l'attente de fin de phrase sur `stop`), l'échange passe à la suite.
  Future<void> skipSpeech() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Valide tout de suite ce qui a été entendu, sans attendre le silence de fin
  /// de phrase (`pauseFor`, puis le résultat final en retard du moteur) :
  /// l'écoute en cours rend [heard] tel qu'affiché. Sans effet si rien n'a
  /// encore été entendu — il n'y a rien à valider.
  void commit() {
    if (_heard.trim().isEmpty) return;
    _finish(_session);
  }

  /// Interrompt tout de suite l'écoute et la voix en cours (bouton « Annuler »
  /// du popup). L'écoute rend alors ce qu'elle avait ; c'est à l'appelant, qui
  /// sait qu'il a annulé, de l'ignorer.
  Future<void> abort() async {
    _finish(_session);
    try {
      await _stt.cancel();
      await _tts.stop();
    } catch (_) {}
  }

  /// Clôt l'écoute [session] avec ce qui a été entendu (`null` si rien) ; sans
  /// effet si une autre écoute a pris le relais.
  void _finish(int session) {
    if (session != _session) return;
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    pending.complete(_heard.trim().isEmpty ? null : _heard);
  }

  /// Parle et attend la fin de la phrase : l'écoute qui suit ne doit pas
  /// transcrire la voix de l'appli.
  Future<void> speak(String text) async {
    try {
      if (!_ttsReady) {
        await _tts.setLanguage('fr-FR');
        await _tts.awaitSpeakCompletion(true);
        _ttsReady = true;
      }
      speaking.value = true;
      await _tts.speak(text);
    } catch (e) {
      debugPrint('[voix] synthèse impossible : $e');
    } finally {
      speaking.value = false;
    }
  }

  /// Ouvre le micro jusqu'à la fin de la phrase et rend la transcription finale,
  /// ou `null` (rien entendu, micro refusé, erreur). Le premier appel demande la
  /// permission `RECORD_AUDIO`.
  Future<String?> listen({Duration maxLength = const Duration(seconds: 10)}) async {
    try {
      if (!_sttReady) {
        _sttReady = await _stt.initialize(
          onError: (e) {
            debugPrint('[voix] erreur : ${e.errorMsg} (définitive : ${e.permanent})');
            // `error_no_match` & co. n'arrivent jamais avec un résultat final :
            // sans cette clôture, l'écoute restait suspendue jusqu'au filet.
            if (_live) _finish(_session);
          },
          onStatus: (status) {
            debugPrint('[voix] état : $status');
            if (status == SpeechToText.listeningStatus) {
              _live = true;
            } else if (_live &&
                (status == SpeechToText.doneStatus ||
                    status == SpeechToText.notListeningStatus)) {
              // Le résultat final suit le `done` de 1 à 3 s (moteur hors ligne) :
              // on l'attend un peu, il clôt l'écoute dès qu'il arrive.
              final session = _session;
              Future.delayed(const Duration(milliseconds: 1500), () => _finish(session));
            }
          },
        );
        debugPrint('[voix] initialisation : $_sttReady');
      }
      if (!_sttReady) return null;

      final session = ++_session;
      _live = false;
      final done = _pending = Completer<String?>();
      _heard = '';
      heard.value = '';
      listening.value = true;
      await _stt.listen(
        listenOptions: SpeechListenOptions(
          localeId: 'fr_FR',
          listenFor: maxLength,
          // Le silence compte aussi *avant* la première parole : la voix de
          // l'appli, l'ouverture du micro et le temps de réagir en mangent
          // plus de 2 s (mesuré : micro coupé à 1,9 s sans un mot). 4 s laissent
          // le temps de commencer, et clôturent la phrase sans trop faire
          // attendre.
          pauseFor: const Duration(seconds: 4),
        ),
        onResult: (r) {
          if (session != _session) return;
          _heard = r.recognizedWords;
          heard.value = _heard;
          debugPrint('[voix] entendu : « $_heard »${r.finalResult ? ' (final)' : ''}');
          if (r.finalResult) _finish(session);
        },
      );
      // Filet : si rien ne clôt l'écoute (coupure, service muet), on rend ce
      // qu'on a entendu plutôt que de rester suspendu.
      return await done.future.timeout(
        maxLength + const Duration(seconds: 3),
        onTimeout: () => _heard.isEmpty ? null : _heard,
      ).then((v) => (v == null || v.trim().isEmpty) ? null : v);
    } catch (e) {
      debugPrint('[voix] écoute impossible : $e');
      return null;
    } finally {
      // `cancel` et non `stop` : `stop` laisse le moteur livrer un résultat final
      // en retard, qui polluerait l'écoute suivante.
      _live = false;
      listening.value = false;
      try {
        await _stt.cancel();
      } catch (_) {}
      // Laisse s'écouler les derniers événements de cette session avant qu'une
      // autre puisse s'ouvrir.
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> dispose() async {
    heard.dispose();
    listening.dispose();
    speaking.dispose();
    try {
      await _stt.cancel();
      await _tts.stop();
    } catch (_) {}
  }
}
