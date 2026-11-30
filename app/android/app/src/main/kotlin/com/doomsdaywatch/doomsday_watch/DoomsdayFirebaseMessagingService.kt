package com.doomsdaywatch.doomsday_watch

import android.util.Log
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Native background receiver for Firebase Cloud Messaging events.
 * Wakes the screen, plays the loud alarm sound, vibrates, and posts
 * the high-priority ongoing notification even when app is killed or phone is locked.
 */
class DoomsdayFirebaseMessagingService : FirebaseMessagingService() {

    companion object {
        private const val TAG = "DoomsdayFCM"
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        Log.d(TAG, "onMessageReceived from: ${remoteMessage.from}")

        val data = remoteMessage.data
        val cinema = data["cinema"]
            ?: remoteMessage.notification?.title
            ?: "Avengers: Doomsday"
        val showtime = data["showtime"] ?: ""
        val format = data["format"] ?: ""

        Log.d(TAG, "Triggering critical alarm for cinema: $cinema, showtime: $showtime, format: $format")

        // Directly trigger the full native alarm (WakeLock, siren audio, vibration, heads-up notification)
        AlarmBroadcastReceiver.schedule(applicationContext, cinema, showtime, format)
    }

    override fun onNewToken(token: String) {
        Log.d(TAG, "New FCM registration token received: $token")
    }
}
