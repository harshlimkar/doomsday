package com.doomsdaywatch.doomsday_watch

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-schedules the alarm after a device reboot, if the alarm was active.
 * We persist alarm state in SharedPreferences so we can restore it.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
            if (prefs.getBoolean("alarm_active", false)) {
                AlarmBroadcastReceiver.schedule(context)
            }
        }
    }
}
