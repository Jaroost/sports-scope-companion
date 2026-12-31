package ch.logicraft.sports.companion

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * « Démarrer l'enregistrement ? » quand un appareil choisi (la télécommande du
 * vélo) se connecte au téléphone, appli fermée comprise : Android réveille
 * [RideReminderReceiver] pour ça, aucun service ne tourne en attendant.
 *
 * Rien n'est démarré d'ici : l'enregistreur est en Dart, et la localisation ne
 * se lance qu'appli à l'écran (pas d'ACCESS_BACKGROUND_LOCATION). Le tap ouvre
 * l'activité avec [EXTRA_START], que Dart consomme.
 */
object RideReminder {
    const val EXTRA_START = "ch.logicraft.sports.companion.START_RIDE"
    private const val PREFS = "ride_reminder"
    private const val CHANNEL_ID = "ride_reminder"
    private const val NOTIFICATION_ID = 4201

    /** Une télécommande qui s'endort et se reconnecte ne doit pas resonner. */
    private const val QUIET_MS = 10 * 60 * 1000L
    private const val TIMEOUT_MS = 15 * 60 * 1000L

    /** Tenu par Dart. Faux dans un processus réveillé à froid, ce qui est juste. */
    private var recording = false
    private var lastShownMs: Long? = null

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun channel(context: Context, messenger: BinaryMessenger, takeStart: () -> Boolean): MethodChannel {
        val app = context.applicationContext
        val channel = MethodChannel(messenger, "sports_scope/ride_reminder")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "bondedDevices" -> result.success(bondedDevices(app))
                "device" -> result.success(
                    prefs(app).getString("address", null)?.let {
                        mapOf("address" to it, "name" to prefs(app).getString("name", it))
                    }
                )
                "setDevice" -> {
                    prefs(app).edit()
                        .putString("address", call.argument<String>("address"))
                        .putString("name", call.argument<String>("name"))
                        .apply()
                    lastShownMs = null
                    result.success(null)
                }
                "setRecording" -> {
                    recording = call.arguments as? Boolean ?: false
                    if (recording) notifications(app).cancel(NOTIFICATION_ID)
                    result.success(null)
                }
                "takeStart" -> result.success(takeStart())
                else -> result.notImplemented()
            }
        }
        return channel
    }

    @SuppressLint("MissingPermission")
    private fun bondedDevices(context: Context): List<Map<String, String>> = try {
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        manager.adapter?.bondedDevices.orEmpty().map {
            mapOf("address" to it.address, "name" to (it.name ?: it.address))
        }
    } catch (e: SecurityException) {
        emptyList()
    }

    fun onConnected(context: Context, address: String) {
        if (recording || address != prefs(context).getString("address", null)) return
        val now = SystemClock.elapsedRealtime()
        lastShownMs?.let { if (now - it < QUIET_MS) return }
        lastShownMs = now

        val open = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        open.putExtra(EXTRA_START, true)
        val tap = PendingIntent.getActivity(
            context, 0, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications(context).createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Rappel de départ", NotificationManager.IMPORTANCE_HIGH)
            )
            Notification.Builder(context, CHANNEL_ID).setTimeoutAfter(TIMEOUT_MS)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }
        notifications(context).notify(
            NOTIFICATION_ID,
            builder
                .setSmallIcon(android.R.drawable.ic_menu_mylocation)
                .setContentTitle("Démarrer l'enregistrement ?")
                .setContentText("Touche pour partir.")
                .setContentIntent(tap)
                .setAutoCancel(true)
                .build(),
        )
    }
}

class RideReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != BluetoothDevice.ACTION_ACL_CONNECTED) return
        val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }
        RideReminder.onConnected(context.applicationContext, device?.address ?: return)
    }
}
