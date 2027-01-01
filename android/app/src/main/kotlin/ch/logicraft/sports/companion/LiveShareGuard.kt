package ch.logicraft.sports.companion

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.net.HttpURLConnection
import java.net.URL

/**
 * Coupe le partage de position quand l'appli est fermée. Dart donne l'adresse
 * et la clé tant que le partage est ouvert ; à la fermeture, il est trop tard
 * pour compter sur lui.
 */
object LiveShareGuard {
    private const val CHANNEL = "sports_scope/live_share"

    @Volatile
    private var target: Pair<String, String>? = null

    fun channel(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "arm" -> {
                    val url = call.argument<String>("url")
                    val key = call.argument<String>("key")
                    if (url != null && key != null) {
                        target = url to key
                        // Le service ne sert qu'à recevoir onTaskRemoved.
                        try {
                            context.startService(Intent(context, LiveShareGuardService::class.java))
                        } catch (_: IllegalStateException) {
                            // Appli passée en arrière-plan entre-temps.
                        }
                    }
                    result.success(null)
                }
                "disarm" -> {
                    target = null
                    context.stopService(Intent(context, LiveShareGuardService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Envoie l'arrêt, en attendant brièvement : le processus peut mourir juste après. */
    fun stopNow() {
        val (url, key) = target ?: return
        target = null
        val sender = Thread {
            try {
                val connection = URL(url).openConnection() as HttpURLConnection
                connection.requestMethod = "DELETE"
                connection.setRequestProperty("X-Live-Key", key)
                connection.setRequestProperty("Accept", "application/json")
                connection.connectTimeout = 2500
                connection.readTimeout = 2500
                connection.responseCode
                connection.disconnect()
            } catch (_: Exception) {
                // Hors réseau : le lancement suivant ou l'expiration s'en chargent.
            }
        }
        sender.start()
        sender.join(3000)
    }
}

class LiveShareGuardService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = START_NOT_STICKY

    override fun onTaskRemoved(rootIntent: Intent?) {
        LiveShareGuard.stopNow()
        stopSelf()
    }
}
