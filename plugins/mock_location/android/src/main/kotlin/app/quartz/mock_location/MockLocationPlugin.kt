package app.quartz.mock_location

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

class MockLocationPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var settings: MockSettings
    private lateinit var providers: MockProviders
    private var activity: ActivityPluginBinding? = null
    private var picking: MethodChannel.Result? = null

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
            "pick" -> pick(call, result)
            "openDeveloperOptions" -> result.success(openDeveloperOptions())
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

    private fun pick(call: MethodCall, result: MethodChannel.Result) {
        val host = activity?.activity
        if (host == null || picking != null) return result.success(null)
        picking = result
        val intent = Intent(host, MapPickerActivity::class.java)
            .putExtra(MapPickerActivity.LABEL, call.argument<String>("label"))
            .putExtra(MapPickerActivity.NOT_READY, call.argument<String>("notReady"))
        settings.custom?.let { intent.putExtra(MapPickerActivity.START, "${it.latitude},${it.longitude}") }
        host.startActivityForResult(intent, PICK)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK) return false
        val point = data.takeIf { resultCode == Activity.RESULT_OK }?.let {
            mapOf(
                "latitude" to it.getDoubleExtra(MapPickerActivity.LATITUDE, 0.0),
                "longitude" to it.getDoubleExtra(MapPickerActivity.LONGITUDE, 0.0),
            )
        }
        picking?.success(point)
        picking = null
        return true
    }

    private fun openDeveloperOptions(): Boolean {
        val flag = Intent.FLAG_ACTIVITY_NEW_TASK
        return try {
            context.startActivity(Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS).addFlags(flag))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activity?.removeActivityResultListener(this)
        activity = null
        picking?.success(null)
        picking = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() {
        activity?.removeActivityResultListener(this)
        activity = null
    }

    private companion object {
        const val PICK = 0x4d4c
    }
}
