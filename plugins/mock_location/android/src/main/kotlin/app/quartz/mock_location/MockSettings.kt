package app.quartz.mock_location

import android.content.Context
import android.content.SharedPreferences

internal class Point(val latitude: Double, val longitude: Double)

/** What the user chose, kept on this side so the service can go on without Quartz's screens. */
internal class MockSettings(context: Context) {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("quartz_mock_location", Context.MODE_PRIVATE)

    var mode: String
        get() = prefs.getString("mode", OFF) ?: OFF
        set(value) = prefs.edit().putString("mode", value).apply()

    var custom by PointPreference("custom")
    var tunnel by PointPreference("tunnel")

    private inner class PointPreference(private val key: String) {
        operator fun getValue(settings: MockSettings, property: Any?): Point? {
            val parts = prefs.getString(key, null)?.split(',')?.map { it.toDoubleOrNull() }
            return Point(parts?.getOrNull(0) ?: return null, parts.getOrNull(1) ?: return null)
        }

        operator fun setValue(settings: MockSettings, property: Any?, value: Point?) =
            prefs.edit().putString(key, value?.run { "$latitude,$longitude" }).apply()
    }

    companion object {
        const val OFF = "off"
        const val TUNNEL = "tunnel"
        const val CUSTOM = "custom"
    }
}
