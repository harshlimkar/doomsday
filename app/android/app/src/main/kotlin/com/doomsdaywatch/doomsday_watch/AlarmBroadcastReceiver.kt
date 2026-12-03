package com.doomsdaywatch.doomsday_watch

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * Handles persistent repeating alarm, customizable per-device alert mode:
 * - "vibrate_only": Urgent continuous vibration only, ZERO audio guaranteed
 * - "sound_vibrate": Loud X-Men siren + continuous vibration
 * - "sound_only": Loud X-Men siren at max volume without vibration
 */
class AlarmBroadcastReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "AlarmBroadcastReceiver"
        const val ACTION_ALARM = "com.doomsdaywatch.ACTION_ALARM"
        const val ACTION_STOP  = "com.doomsdaywatch.ACTION_STOP"
        const val CHANNEL_ID_SOUND   = "doomsday_alarm_sound_v4"
        const val CHANNEL_ID_VIBRATE = "doomsday_alarm_vibrate_v4"
        const val NOTIF_ID     = 1001
        const val REQUEST_CODE = 42
        private const val INTERVAL_MS = 30_000L   // 30 seconds

        private var mediaPlayer: MediaPlayer? = null
        private var fallbackRingtone: Ringtone? = null
        private var wakeLock: PowerManager.WakeLock? = null
        private var activeVibrator: Vibrator? = null
        private var isVibrating = false

        fun isPlaying(): Boolean {
            return try {
                (mediaPlayer?.isPlaying == true) || (fallbackRingtone?.isPlaying == true) || isVibrating
            } catch (e: Exception) {
                false
            }
        }

        /**
         * Resolves the alert mode with 100% precision by inspecting both
         * Flutter's SharedPreferences and Android's native preferences.
         */
        fun getResolvedAlertMode(context: Context): String {
            // 1. Check Flutter's SharedPreferences (where the user's UI selection is written directly)
            try {
                val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val flutterMode = flutterPrefs.getString("flutter.alert_mode", null)
                if (!flutterMode.isNullOrEmpty()) {
                    Log.d(TAG, "getResolvedAlertMode: found '$flutterMode' in FlutterSharedPreferences")
                    return flutterMode
                }
            } catch (e: Exception) {
                Log.w(TAG, "Error reading FlutterSharedPreferences: $e")
            }

            // 2. Check native doomsday_prefs
            try {
                val nativePrefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
                val nativeMode = nativePrefs.getString("alert_mode", null)
                if (!nativeMode.isNullOrEmpty()) {
                    Log.d(TAG, "getResolvedAlertMode: found '$nativeMode' in doomsday_prefs")
                    return nativeMode
                }
            } catch (e: Exception) {
                Log.w(TAG, "Error reading doomsday_prefs: $e")
            }

            return "vibrate_only"
        }

        fun getVibrator(context: Context): Vibrator? {
            return try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vm?.defaultVibrator ?: (context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)
                } else {
                    @Suppress("DEPRECATION")
                    context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to get Vibrator service", e)
                null
            }
        }

        fun startVibration(context: Context) {
            isVibrating = true
            try {
                val vibrator = getVibrator(context) ?: return
                activeVibrator = vibrator

                if (!vibrator.hasVibrator()) {
                    Log.w(TAG, "Device reports hasVibrator() == false")
                    return
                }

                // Pattern: 0ms delay, 800ms buzz, 300ms pause, 800ms buzz, 300ms pause, repeat from index 0
                val pattern = longArrayOf(0, 800, 300, 800, 300)

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    // Android 13+ (API 33+)
                    val vibrationAttributes = android.os.VibrationAttributes.Builder()
                        .setUsage(android.os.VibrationAttributes.USAGE_ALARM)
                        .build()
                    val effect = VibrationEffect.createWaveform(pattern, 0)
                    vibrator.vibrate(effect, vibrationAttributes)
                    Log.i(TAG, "Triggered USAGE_ALARM continuous vibration on Android 13+")
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    // Android 8.0 to Android 12 (API 26 to 32)
                    val audioAttributes = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    val effect = VibrationEffect.createWaveform(pattern, 0)
                    vibrator.vibrate(effect, audioAttributes)
                    Log.i(TAG, "Triggered USAGE_ALARM continuous vibration on Android 8.0-12")
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(pattern, 0)
                    Log.i(TAG, "Triggered legacy repeating vibration")
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start continuous vibration, attempting fallback", e)
                try {
                    @Suppress("DEPRECATION")
                    val v = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                    @Suppress("DEPRECATION")
                    v?.vibrate(longArrayOf(0, 800, 300, 800, 300), 0)
                } catch (e2: Exception) {
                    Log.e(TAG, "Fallback vibration also failed", e2)
                }
            }
        }

        fun stopVibration(context: Context) {
            isVibrating = false
            try {
                activeVibrator?.cancel()
            } catch (e: Exception) {
                Log.w(TAG, "Error cancelling active vibrator", e)
            }
            activeVibrator = null
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vm?.defaultVibrator?.cancel()
                }
            } catch (_: Exception) {}
            try {
                @Suppress("DEPRECATION")
                val v = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                @Suppress("DEPRECATION")
                v?.cancel()
            } catch (_: Exception) {}
        }

        /** Schedule the repeating alarm and trigger alert according to user's saved preference. */
        fun schedule(context: Context, cinema: String? = null, showtime: String? = null, format: String? = null) {
            Log.d(TAG, "schedule() called for $cinema")
            cancel(context)

            try {
                val prefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
                val editor = prefs.edit()
                if (!cinema.isNullOrEmpty()) editor.putString("alert_cinema", cinema)
                if (!showtime.isNullOrEmpty()) editor.putString("alert_showtime", showtime)
                if (!format.isNullOrEmpty()) editor.putString("alert_format", format)
                editor.apply()
            } catch (_: Exception) {}

            // 1. Create channels
            createChannels(context)

            // 2. Play alert (vibrate only, sound+vibrate, or sound only based on preference)
            playAlarm(context)

            // 3. Show lock screen notification with cinema details & STOP action
            showNotification(context, cinema, showtime, format)

            // 4. Schedule recurring triggers
            try {
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                val pi = alarmIntent(context, cinema, showtime, format)
                if (am != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setExactAndAllowWhileIdle(
                            AlarmManager.RTC_WAKEUP,
                            System.currentTimeMillis() + INTERVAL_MS,
                            pi,
                        )
                    } else {
                        am.setRepeating(
                            AlarmManager.RTC_WAKEUP,
                            System.currentTimeMillis() + INTERVAL_MS,
                            INTERVAL_MS,
                            pi,
                        )
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "Could not set exact alarm trigger: $e")
            }
        }

        /** Cancel all pending alarms, silence media player/ringtone, stop vibration and dismiss notification. */
        fun cancel(context: Context) {
            Log.d(TAG, "cancel() called")
            try {
                val prefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
                prefs.edit().putBoolean("alarm_active", false).apply()
            } catch (_: Exception) {}

            // 1. Stop MediaPlayer
            try {
                mediaPlayer?.let {
                    if (it.isPlaying) it.stop()
                    it.reset()
                    it.release()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error stopping mediaPlayer", e)
            }
            mediaPlayer = null

            // 1b. Stop fallback Ringtone
            try {
                fallbackRingtone?.let {
                    if (it.isPlaying) it.stop()
                }
            } catch (_: Exception) {}
            fallbackRingtone = null

            // 2. Stop Vibrator
            stopVibration(context)

            // 3. Release WakeLock
            try {
                if (wakeLock?.isHeld == true) {
                    wakeLock?.release()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error releasing wakeLock", e)
            }
            wakeLock = null

            // 4. Cancel AlarmManager
            try {
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                am?.cancel(alarmIntent(context))
            } catch (e: Exception) {
                Log.e(TAG, "Error cancelling alarm", e)
            }

            // 5. Cancel Notification
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                nm?.cancel(NOTIF_ID)
            } catch (e: Exception) {
                Log.e(TAG, "Error cancelling notification", e)
            }
        }

        private fun alarmIntent(context: Context, cinema: String? = null, showtime: String? = null, format: String? = null): PendingIntent {
            val intent = Intent(context, AlarmBroadcastReceiver::class.java).apply {
                action = ACTION_ALARM
                if (cinema != null) putExtra("cinema", cinema)
                if (showtime != null) putExtra("showtime", showtime)
                if (format != null) putExtra("format", format)
            }
            return PendingIntent.getBroadcast(
                context, REQUEST_CODE, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        fun playAlarm(context: Context) {
            val prefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
            try {
                prefs.edit().putBoolean("alarm_active", true).apply()
            } catch (_: Exception) {}

            // Strictly read user's saved customized preference via getResolvedAlertMode!
            val alertMode = getResolvedAlertMode(context)
            val shouldVibrate = (alertMode == "sound_vibrate" || alertMode == "vibrate_only")
            val shouldPlayAudio = (alertMode == "sound_vibrate" || alertMode == "sound_only")

            Log.i(TAG, "===> playAlarm triggered! AlertMode: '$alertMode' | shouldVibrate=$shouldVibrate | shouldPlayAudio=$shouldPlayAudio")

            // A. Acquire wake lock to wake screen if phone is locked
            try {
                val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                if (wakeLock == null) {
                    @Suppress("DEPRECATION")
                    wakeLock = pm.newWakeLock(
                        PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP or PowerManager.ON_AFTER_RELEASE,
                        "DoomsdayWatch:AlarmWakeLock"
                    )
                }
                if (wakeLock?.isHeld != true) {
                    wakeLock?.acquire(120_000L) // 2 minutes wake lock
                    Log.d(TAG, "WakeLock acquired")
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to acquire WakeLock", e)
            }

            // B. If audio is disabled, FORCE SILENCE and return immediately
            if (!shouldPlayAudio) {
                Log.i(TAG, "Audio is disabled for mode '$alertMode'. STRICTLY MUTING ALL AUDIO.")
                try {
                    mediaPlayer?.let {
                        if (it.isPlaying) it.stop()
                        it.reset()
                        it.release()
                    }
                } catch (_: Exception) {}
                mediaPlayer = null
                try {
                    fallbackRingtone?.stop()
                } catch (_: Exception) {}
                fallbackRingtone = null
            } else {
                // Audio IS enabled: set volume to max
                try {
                    val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                    audioManager.setStreamVolume(AudioManager.STREAM_ALARM, maxVol, 0)
                } catch (e: Exception) {
                    Log.w(TAG, "Could not set volume: $e")
                }
            }

            // C. Vibrate continuously (ONLY if vibration enabled for this mode)
            if (shouldVibrate) {
                startVibration(context)
            } else {
                stopVibration(context)
            }

            // D. Audio Siren Playback (ONLY if user chose sound_vibrate or sound_only)
            if (shouldPlayAudio) {
                if (isPlaying() && (mediaPlayer?.isPlaying == true || fallbackRingtone?.isPlaying == true)) {
                    Log.d(TAG, "Audio is already playing, skipping duplicate play")
                    return
                }

                try {
                    mediaPlayer?.stop()
                    mediaPlayer?.reset()
                    mediaPlayer?.release()
                } catch (_: Exception) {}
                mediaPlayer = null

                // Method 1: openRawResourceFd with AudioAttributes set BEFORE prepare()
                try {
                    val afd = context.resources.openRawResourceFd(R.raw.to_me_my_x_men)
                    mediaPlayer = MediaPlayer().apply {
                        setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                        )
                        setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                        afd.close()
                        isLooping = true
                        setVolume(1.0f, 1.0f)
                        prepare()
                        start()
                    }
                    Log.d(TAG, "MediaPlayer successfully started to_me_my_x_men via openRawResourceFd")
                } catch (e: Exception) {
                    Log.w(TAG, "openRawResourceFd failed, attempting simple MediaPlayer.create: $e")
                    try {
                        mediaPlayer = MediaPlayer.create(context, R.raw.to_me_my_x_men)?.apply {
                            isLooping = true
                            setVolume(1.0f, 1.0f)
                            start()
                        }
                        if (mediaPlayer != null) {
                            Log.d(TAG, "MediaPlayer successfully started via MediaPlayer.create")
                        }
                    } catch (e2: Exception) {
                        Log.w(TAG, "MediaPlayer.create failed: $e2")
                        mediaPlayer = null
                    }
                }

                // Method 2: Fallback to System Alarm Ringtone
                if (mediaPlayer == null || mediaPlayer?.isPlaying != true) {
                    try {
                        val alertUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        if (alertUri != null) {
                            val ringtone = RingtoneManager.getRingtone(context, alertUri)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                ringtone.isLooping = true
                            }
                            ringtone.audioAttributes = AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                            ringtone.play()
                            fallbackRingtone = ringtone
                            Log.d(TAG, "RingtoneManager successfully started fallback alarm")
                        }
                    } catch (e3: Exception) {
                        Log.e(TAG, "Ringtone fallback failed: $e3")
                    }
                }
            }
        }

        fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

                // Clean up any legacy v3 channels
                try {
                    nm.deleteNotificationChannel("doomsday_alarm_v3")
                    nm.deleteNotificationChannel("doomsday_alarm_sound_v3")
                    nm.deleteNotificationChannel("doomsday_alarm_vibrate_v3")
                } catch (_: Exception) {}

                val pattern = longArrayOf(0, 800, 300, 800, 300)

                // Sound Channel: audio handled by controlled MediaPlayer
                if (nm.getNotificationChannel(CHANNEL_ID_SOUND) == null) {
                    val chSound = NotificationChannel(
                        CHANNEL_ID_SOUND,
                        "Doomsday Alarm (Sound + Vibrate)",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Alerts with loud X-Men siren sound and vibration"
                        enableVibration(true)
                        vibrationPattern = pattern
                        lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
                        setBypassDnd(true)
                        setSound(null, null)
                    }
                    nm.createNotificationChannel(chSound)
                }

                // Vibrate-Only Channel: Guaranteed silent audio
                if (nm.getNotificationChannel(CHANNEL_ID_VIBRATE) == null) {
                    val chVibrate = NotificationChannel(
                        CHANNEL_ID_VIBRATE,
                        "Doomsday Alarm (Vibrate Only)",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Discreet alerts with vibration only, zero sound"
                        enableVibration(true)
                        vibrationPattern = pattern
                        lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
                        setBypassDnd(true)
                        setSound(null, null)
                    }
                    nm.createNotificationChannel(chVibrate)
                }
            }
        }

        fun showNotification(context: Context, cinemaArg: String? = null, showtimeArg: String? = null, formatArg: String? = null) {
            val prefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
            val cinema = cinemaArg ?: prefs.getString("alert_cinema", null) ?: "Chennai Cinemas"
            val showtime = showtimeArg ?: prefs.getString("alert_showtime", null) ?: ""
            val format = formatArg ?: prefs.getString("alert_format", null) ?: ""
            val alertMode = getResolvedAlertMode(context)

            val shouldVibrate = (alertMode == "sound_vibrate" || alertMode == "vibrate_only")
            val isVibrateOnly = (alertMode == "vibrate_only")
            val channelId = if (isVibrateOnly) CHANNEL_ID_VIBRATE else CHANNEL_ID_SOUND
            val stopActionText = if (isVibrateOnly) "STOP VIBRATION" else "STOP ALARM"

            val pattern = longArrayOf(0, 800, 300, 800, 300)

            val stopIntent = Intent(context, AlarmBroadcastReceiver::class.java).apply {
                action = ACTION_STOP
            }
            val stopPi = PendingIntent.getBroadcast(
                context, REQUEST_CODE + 1, stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            // Launch app on tap & as full-screen intent when locked
            val openIntent = context.packageManager
                .getLaunchIntentForPackage(context.packageName)
                ?.apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
                }
            val openPi = PendingIntent.getActivity(
                context, 0, openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val titleText = "🚨 NEW TICKET OPEN: $cinema"
            val contentText = if (showtime.isNotEmpty()) "Showtime: $showtime ($format) — Just opened! Tap to book now!" else "New tickets detected! Tap to open, STOP to silence."

            val builder = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle(titleText)
                .setContentText(contentText)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(false)
                .setOngoing(true)
                .setContentIntent(openPi)
                .setFullScreenIntent(openPi, true)
                .addAction(android.R.drawable.ic_media_pause, stopActionText, stopPi)
                .setSound(null)

            if (shouldVibrate) {
                builder.setVibrate(pattern)
            } else {
                builder.setVibrate(longArrayOf(0))
            }

            val notif = builder.build()
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(NOTIF_ID, notif)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        Log.d(TAG, "onReceive action: ${intent.action}")
        when (intent.action) {
            ACTION_STOP -> {
                cancel(context)
                val prefs = context.getSharedPreferences("doomsday_prefs", Context.MODE_PRIVATE)
                prefs.edit().putBoolean("alarm_active", false).apply()
            }
            ACTION_ALARM -> {
                val cinema = intent.getStringExtra("cinema")
                val showtime = intent.getStringExtra("showtime")
                val format = intent.getStringExtra("format")
                createChannels(context)
                playAlarm(context)
                showNotification(context, cinema, showtime, format)

                // Reschedule for next tick if still active
                try {
                    val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                    val pi = alarmIntent(context, cinema, showtime, format)
                    if (am != null) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            am.setExactAndAllowWhileIdle(
                                AlarmManager.RTC_WAKEUP,
                                System.currentTimeMillis() + INTERVAL_MS,
                                pi,
                            )
                        } else {
                            am.setRepeating(
                                AlarmManager.RTC_WAKEUP,
                                System.currentTimeMillis() + INTERVAL_MS,
                                INTERVAL_MS,
                                pi,
                            )
                        }
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "Could not reschedule alarm: $e")
                }
            }
        }
    }
}
