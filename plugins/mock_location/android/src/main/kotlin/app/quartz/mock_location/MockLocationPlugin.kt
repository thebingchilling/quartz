package app.quartz.mock_location

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MockLocationPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var settings: MockSettings
    private lateinit var providers: MockProviders

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        settings = MockSettings(context)
        providers = MockProviders(context)
        channel = MethodChannel(binding.binaryMessenger, "app.quartz/mock_location")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) =
        channel.setMethodCallHandler(null)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "resume" -> result.success(apply())
            "setMode" -> {
                settings.mode = call.arguments<String>() ?: MockSettings.OFF
                result.success(apply())
            }
            "setCustom" -> {
                settings.custom = call.point()
                result.success(apply())
            }
            "setTunnel" -> {
                settings.tunnel = call.point()
                result.success(status())
            }
            "openMaps" -> result.success(openMaps())
            "openDeveloperOptions" ->
                result.success(open(Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)))
            else -> result.notImplemented()
        }
    }

    private fun MethodCall.point(): Point? {
        return Point(argument("latitude") ?: return null, argument("longitude") ?: return null)
    }

    private fun status() = mapOf(
        "allowed" to providers.allowed,
        "mode" to settings.mode,
        "state" to MockLocationService.state.name,
        "latitude" to settings.custom?.latitude,
        "longitude" to settings.custom?.longitude,
    )

    private fun apply(): Map<String, Any?> {
        if (settings.mode == MockSettings.OFF) {
            context.stopService(MockLocationService.intent(context))
            providers.clear()
        } else {
            try {
                // Unlike startForegroundService, stopping it again right away can't crash Quartz.
                context.startService(MockLocationService.intent(context))
            } catch (_: IllegalStateException) {
                // Quartz was started in the background; opening it starts the mock again.
            }
        }
        return status()
    }

    private fun open(intent: Intent) = try {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun openMaps(): Boolean {
        fun maps() = Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/maps"))
        return open(maps().setPackage("com.google.android.apps.maps")) || open(maps())
    }
}
