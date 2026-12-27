package app.quartz.mock_location

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/** Repeats the chosen location every second, since apps ignore one that gets old. */
class MockLocationService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val beat = Runnable(::tick)
    private val settings by lazy { MockSettings(this) }
    private val providers by lazy { MockProviders(this) }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) settings.mode = MockSettings.OFF
        try {
            showNotification()
        } catch (_: IllegalStateException) {
            // Android may not let it back in by itself; Quartz starts it again when opened.
            stopSelf()
            return START_NOT_STICKY
        }
        if (settings.mode == MockSettings.OFF) {
            stopSelf()
            return START_NOT_STICKY
        }
        tick()
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(beat)
        providers.clear()
        state = State.IDLE
        super.onDestroy()
    }

    private fun tick() {
        handler.removeCallbacks(beat)
        val point = point()
        state = try {
            when {
                !providers.allowed -> rest(State.NOT_ALLOWED)
                // An emergency call may need to tell where the phone really is.
                inPhoneCall() -> rest(State.CALL)
                point == null -> rest(State.WAITING)
                else -> State.MOCKING.also { providers.report(point) }
            }
        } catch (_: SecurityException) {
            State.NOT_ALLOWED.also { providers.clear() }
        } catch (_: IllegalArgumentException) {
            // Someone else removed a provider; the next beat adds it again.
            State.WAITING.also { providers.clear() }
        }
        handler.postDelayed(beat, BEAT_MILLIS)
    }

    /** Gives the real location back, once rather than every second. */
    private fun rest(next: State) = next.also { if (state != next) providers.clear() }

    private fun point() = when (settings.mode) {
        MockSettings.CUSTOM -> settings.custom
        MockSettings.TUNNEL -> if (vpnIsUp()) settings.tunnel else null
        else -> null
    }

    private fun inPhoneCall() =
        getSystemService(AudioManager::class.java).mode == AudioManager.MODE_IN_CALL

    @Suppress("DEPRECATION")
    private fun vpnIsUp(): Boolean {
        val manager = getSystemService(ConnectivityManager::class.java)
        return manager.allNetworks.any {
            manager.getNetworkCapabilities(it)
                ?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true
        }
    }

    private fun showNotification() {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, text("Mock location", "模拟位置"), NotificationManager.IMPORTANCE_LOW),
            )
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val stop = PendingIntent.getService(
            this, 0, intent(this).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = builder
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle(text("Mock location is on", "模拟位置已开启"))
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(null, text("Turn off", "关闭"), stop).build(),
            )
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification)
        }
    }

    private fun text(english: String, chinese: String) =
        if (resources.configuration.locales[0].language == "zh") chinese else english

    internal enum class State { IDLE, WAITING, MOCKING, CALL, NOT_ALLOWED }

    companion object {
        private const val ACTION_STOP = "app.quartz.mock_location.STOP"
        private const val CHANNEL = "mock_location"
        private const val ID = 0x4d4c
        private const val BEAT_MILLIS = 1_000L

        @Volatile
        internal var state = State.IDLE
            private set

        internal fun intent(context: Context) = Intent(context, MockLocationService::class.java)
    }
}
