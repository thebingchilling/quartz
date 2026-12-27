package app.quartz.root_options

import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Reads what the Quartz Bridge module reports. Quartz itself never uses root. */
class RootOptionsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "app.quartz/root_options")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "status") return result.notImplemented()
        thread(name = "RootOptions") {
            // The provider is missing without the module, and refuses a Quartz with another signature.
            val status = runCatching {
                context.contentResolver.call(MODULE, "status", null, null)?.toMap()
            }.getOrNull()
            main.post { result.success(status) }
        }
    }

    @Suppress("DEPRECATION")
    private fun Bundle.toMap(): Map<String, Any?> = keySet().associateWith { key ->
        when (val value = get(key)) {
            is Bundle -> value.toMap()
            else -> value
        }
    }

    private companion object {
        val MODULE: Uri = Uri.parse("content://app.quartz.bridge.status")
    }
}
