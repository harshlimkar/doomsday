package com.doomsdaywatch.doomsday_watch

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat

/**
 * Receives the repeating alarm intent every 30 s and plays sound + vibration.
 * Also creates the notification so the user sees it on the lock screen.
 */
class AlarmBroadcastReceiver : BroadcastReceiver() {

    companion object {
        const val ACTION_ALARM = "com.doomsdaywatch.ACTION_ALARM"
        const val ACTION_STOP  = "com.doomsdaywatch.ACTION_STOP"
        const val CHANNEL_ID   = "doomsday_alarm"
        const val NOTIF_ID     = 1001
        const val REQUEST_CODE = 42
        private const val INTERVAL_MS = 30_000L   // 30 seconds

        /** Schedule the first (and recurring) alarm. */
        fun schedule(context: Context) {
            cancel(context)                        // clear any stale alarm
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pi = alarmIntent(context)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
                am.setRepeating(
                    AlarmManager.RTC_WAKEUP,
                    System.currentTimeMillis(),
                    INTERVAL_MS,
                    pi,
                )
            } else {
                am.setRepeating(
                    AlarmManager.RTC_WAKEUP,
                    System.currentTimeMillis(),
                    INTERVAL_MS,
                    pi,
                )
            }
        }

        /** Cancel all pending alarms and silence audio. */
        fun cancel(context: Context) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.cancel(alarmIntent(context))
            // dismiss notification
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(NOTIF_ID)
        }

        private fun alarmIntent(context: Context): PendingIntent {
            val intent = Intent(context, AlarmBroadcastReceiver::class.java).apply {
                action = ACTION_ALARM
            }
            return PendingIntent.getBroadcast(
                context, REQUEST_CODE, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_STOP -> {
                cancel(context)
                return
            }
            ACTION_ALARM -> {
                createChannel(context)
                playAlarm(context)
                showNotification(context)
            }
        }
    }

    // ── Notification channel ──────────────────────────────────────────────────

    private fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_ID) != null) return
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Doomsday Alarm",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                setSound(alarmUri, attrs)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 300, 500)
            }
            nm.createNotificationChannel(ch)
        }
    }

    // ── Alarm sound + vibration ───────────────────────────────────────────────

    private fun playAlarm(context: Context) {
        // Vibrate
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            vm.defaultVibrator.vibrate(
                VibrationEffect.createWaveform(longArrayOf(0, 500, 300, 500), -1)
            )
        } else {
            @Suppress("DEPRECATION")
            val v = context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                v.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 500, 300, 500), -1))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(longArrayOf(0, 500, 300, 500), -1)
            }
        }
    }

    // ── Notification with STOP action ─────────────────────────────────────────

    private fun showNotification(context: Context) {
        val stopIntent = Intent(context, AlarmBroadcastReceiver::class.java).apply {
            action = ACTION_STOP
        }
        val stopPi = PendingIntent.getBroadcast(
            context, REQUEST_CODE + 1, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        // Tapping the notification opens the app
        val openIntent = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP }
        val openPi = PendingIntent.getActivity(
            context, 0, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)

        val notif = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle("🎬 Tickets Available!")
            .setContentText("Avengers: Doomsday – tap to open app, STOP to silence")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setSound(alarmUri)
            .setVibrate(longArrayOf(0, 500, 300, 500))
            .setAutoCancel(false)
            .setOngoing(true)
            .setContentIntent(openPi)
            .addAction(android.R.drawable.ic_media_pause, "STOP", stopPi)
            .build()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIF_ID, notif)
    }
}
