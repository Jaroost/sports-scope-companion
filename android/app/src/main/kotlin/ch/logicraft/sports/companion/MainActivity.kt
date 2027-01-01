package ch.logicraft.sports.companion

import android.content.Intent
import android.view.KeyEvent
import android.view.WindowManager
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var remoteKeys: RemoteKeys? = null
    private var bleRelay: BleRelay? = null
    private var rideReminder: MethodChannel? = null

    /** La notification de départ a été touchée : Dart est prévenu, puis consomme. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.hasExtra(RideReminder.EXTRA_START)) {
            rideReminder?.invokeMethod("startRequested", null)
        }
    }

    /** Une seule fois : rouvrir l'appli depuis les récentes ne doit rien relancer. */
    private fun takeStartRequest(): Boolean {
        val current = intent ?: return false
        val requested = current.getBooleanExtra(RideReminder.EXTRA_START, false) &&
            current.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        current.removeExtra(RideReminder.EXTRA_START)
        return requested
    }

    /**
     * Laisse la sonde de la télécommande voir chaque touche avant son routage
     * (voir [RemoteKeys.probe]), puis rend au téléphone ses propres boutons de
     * volume (voir [RemoteKeys.interceptPhoneVolume]) : tout le reste suit son
     * chemin normal.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        remoteKeys?.probe(event)
        if (remoteKeys?.interceptPhoneVolume(event) == true) return true
        return super.dispatchKeyEvent(event)
    }

    /** Quitter par « retour » ferme l'appli sans passer par les récentes. */
    override fun onDestroy() {
        if (isFinishing) LiveShareGuard.stopNow()
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        remoteKeys?.dispose()
        remoteKeys = null
        bleRelay?.shutdown()
        bleRelay = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Baromètre, luminosité et boussole. Rien ne s'allume ici : chaque capteur
        // ne démarre qu'au premier abonné, côté Dart.
        PhoneSensors(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        // Banc d'essai de la télécommande : la session média ne s'active qu'au
        // premier abonné, côté Dart.
        // Un moteur recréé (rotation, reprise après arrière-plan) repasse ici : sans
        // libérer l'ancienne instance, deux sessions média « SportsScopeRemote »
        // coexistent et se disputent les touches — la moitié se perdait.
        remoteKeys?.dispose()
        remoteKeys = RemoteKeys(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        // Le relais n'annonce rien tant que Dart n'a pas fait `start`.
        bleRelay?.shutdown()
        bleRelay = BleRelay(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        rideReminder = RideReminder.channel(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger,
            ::takeStartRequest,
        )

        MediaControl(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        TorchControl(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        LiveShareGuard.channel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, COOKIES_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "flush") {
                    flushCookies()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setBrightness" -> {
                        setBrightness(call.arguments as? Double)
                        result.success(null)
                    }
                    "setKeepScreenOn" -> {
                        setKeepScreenOn(call.arguments as? Boolean ?: false)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Android n'écrit les cookies du WebView sur disque qu'avec retard : un
     * processus tué juste après la connexion (`flutter run`, appli balayée)
     * perd le cookie de session alors que `site_session.json`, lui, est déjà
     * écrit — l'icône du profil dit « connecté » devant une navigation anonyme.
     */
    private fun flushCookies() {
        CookieManager.getInstance().flush()
    }

    /**
     * Règle le rétroéclairage pour cette fenêtre seulement — pas le réglage
     * système. Android le rend donc à sa valeur habituelle dès que l'appli
     * passe en arrière-plan, et l'utilisateur ne retrouve pas son téléphone
     * assombri si l'appli meurt en pleine veille de navigation.
     *
     * `BRIGHTNESS_OVERRIDE_NONE` (-1) rend la main au réglage système ; c'est
     * aussi le repli quand l'argument n'est pas un nombre exploitable.
     */
    private fun setBrightness(level: Double?) {
        val value = level?.toFloat() ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE

        // Le canal arrive déjà sur le thread principal, mais la navigation peut
        // rappeler cette méthode depuis un rechargement de page : on ne fait pas
        // reposer une écriture sur la fenêtre sur cette hypothèse.
        runOnUiThread {
            window.attributes = window.attributes.apply { screenBrightness = value }
        }
    }

    /**
     * Empêche (ou laisse) l'écran s'éteindre tout seul, pour cette fenêtre
     * seulement — même portée que [setBrightness], donc pas de veille oubliée
     * allumée si l'appli meurt en pleine page. Sert au banc de sniff GATT
     * (`GattSniffPage`) : un test de geste bouton se joue sur plusieurs
     * dizaines de secondes, largement au-delà du délai de veille du
     * téléphone, et une capture coupée par l'écran qui s'éteint perdrait la
     * trame qu'on attendait.
     */
    private fun setKeepScreenOn(keepOn: Boolean) {
        runOnUiThread {
            if (keepOn) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
    }

    override fun onPause() {
        flushCookies()
        super.onPause()
    }

    companion object {
        private const val COOKIES_CHANNEL = "sports_scope/cookies"
        private const val SCREEN_CHANNEL = "sports_scope/screen"
    }
}
