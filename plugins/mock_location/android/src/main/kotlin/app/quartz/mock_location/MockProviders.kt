package app.quartz.mock_location

import android.app.AppOpsManager
import android.content.Context
import android.location.Location
import android.location.LocationManager
import android.location.provider.ProviderProperties
import android.os.Build
import android.os.Process
import android.os.SystemClock

/** Android's own mock location feature: test providers standing in for the real ones. */
internal class MockProviders(private val context: Context) {
    private val manager = context.getSystemService(LocationManager::class.java)
    private val names = listOfNotNull(
        LocationManager.GPS_PROVIDER,
        LocationManager.NETWORK_PROVIDER,
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) LocationManager.FUSED_PROVIDER else null,
    )
    private var added = false

    val allowed: Boolean
        get() {
            val ops = context.getSystemService(AppOpsManager::class.java)
            val uid = Process.myUid()
            val op = AppOpsManager.OPSTR_MOCK_LOCATION
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ops.unsafeCheckOpNoThrow(op, uid, context.packageName)
            } else {
                @Suppress("DEPRECATION")
                ops.checkOpNoThrow(op, uid, context.packageName)
            }
            return mode == AppOpsManager.MODE_ALLOWED
        }

    fun report(point: Point) {
        if (!added) {
            // Android refuses a second test provider of one name, and an earlier run can leave one.
            clear()
            names.forEach { name ->
                add(name)
                manager.setTestProviderEnabled(name, true)
            }
            added = true
        }
        names.forEach { manager.setTestProviderLocation(it, location(it, point)) }
    }

    fun clear() {
        added = false
        names.forEach { name ->
            try {
                manager.removeTestProvider(name)
            } catch (_: IllegalArgumentException) {
            } catch (_: SecurityException) {
            }
        }
    }

    private fun add(name: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val properties = ProviderProperties.Builder()
                .setHasAltitudeSupport(true)
                .setHasSpeedSupport(true)
                .setHasBearingSupport(true)
                .setPowerUsage(ProviderProperties.POWER_USAGE_LOW)
                .setAccuracy(ProviderProperties.ACCURACY_FINE)
                .build()
            manager.addTestProvider(name, properties)
        } else {
            @Suppress("DEPRECATION", "WrongConstant")
            manager.addTestProvider(name, false, false, false, false, true, true, true, 1, 1)
        }
    }

    private fun location(name: String, point: Point) = Location(name).apply {
        latitude = point.latitude
        longitude = point.longitude
        accuracy = 5f
        speed = 0f
        time = System.currentTimeMillis()
        elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos()
    }
}
