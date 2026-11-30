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
                val cinema = call.argument<String>("cinema")
                val showtime = call.argument<String>("showtime")
                val format = call.argument<String>("format")

                val editor = prefs.edit().putBoolean("alarm_active", true)
                if (cinema != null) editor.putString("alert_cinema", cinema)
                if (showtime != null) editor.putString("alert_showtime", showtime)
                if (format != null) editor.putString("alert_format", format)
                editor.apply()

                AlarmBroadcastReceiver.schedule(ctx, cinema, showtime, format)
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
            "setAlertMode" -> {
                val mode = call.argument<String>("mode") ?: "vibrate_only"
                prefs.edit().putString("alert_mode", mode).apply()
                try {
                    val flutterPrefs = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    flutterPrefs.edit().putString("flutter.alert_mode", mode).apply()
                } catch (_: Exception) {}
                result.success(null)
            }
            "testVibrate" -> {
                AlarmBroadcastReceiver.startVibration(ctx)
                android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                    AlarmBroadcastReceiver.stopVibration(ctx)
                }, 800L)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }
}
