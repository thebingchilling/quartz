package app.quartz.root_options

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Reads what the Quartz Bridge module reports. Quartz itself never uses root. */
class RootOptionsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "app.quartz/root_options")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "status") return result.notImplemented()
        worker.execute {
            val status = runCatching { askModule() }.getOrNull()
            main.post { result.success(status) }
        }
    }

    // With a stable client, Android would kill Quartz and its VPN if the module died mid-call.
    private fun askModule(): Map<String, Any?>? {
        val provider = context.packageManager.resolveContentProvider(AUTHORITY, 0)
        if (provider?.packageName != MODULE) return null
        return context.contentResolver.acquireUnstableContentProviderClient(AUTHORITY)?.use {
            it.call("status", null, null)?.toMap()
        }
    }

    @Suppress("DEPRECATION")
    private fun Bundle.toMap(): Map<String, Any?> = keySet().associateWith { key ->
        when (val value = get(key)) {
            is Bundle -> value.toMap()
            is String, is Boolean, is Int -> value
            is List<*> -> value.filterIsInstance<String>()
            else -> null
        }
    }

    private companion object {
        const val MODULE = "app.quartz.bridge"
        const val AUTHORITY = "$MODULE.status"
    }
}
