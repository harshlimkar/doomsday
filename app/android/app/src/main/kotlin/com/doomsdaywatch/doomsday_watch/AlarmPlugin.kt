package com.doomsdaywatch.doomsday_watch

import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Flutter ↔ Kotlin bridge for alarm control.
 * Channel: "com.doomsdaywatch/alarm"
 * Methods: "start" / "stop"
 */
class AlarmPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var ctx: Context

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        ctx = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.doomsdaywatch/alarm")
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val prefs = ctx.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
        when (call.method) {
            "start" -> {
                AlarmBroadcastReceiver.schedule(ctx)
                prefs.edit().putBoolean("alarm_active", true).apply()
                result.success(null)
            }
            "stop" -> {
                AlarmBroadcastReceiver.cancel(ctx)
                prefs.edit().putBoolean("alarm_active", false).apply()
                result.success(null)
            }
            "isPlaying" -> {
                val active = AlarmBroadcastReceiver.isPlaying() || prefs.getBoolean("alarm_active", false)
                result.success(active)
            }
            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }
}
